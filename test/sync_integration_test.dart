import 'dart:io';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sip_bumil_backend/server.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/app_repository.dart';
import 'package:sip_bumil_flutter/services/backend_api_client.dart';
import 'package:sip_bumil_flutter/services/sync_service.dart';
import 'package:sip_bumil_flutter/services/sync_transport.dart';

class _FakeSyncTransport implements SyncTransport {
  bool failPush = false;
  int pushCalls = 0;
  List<Map<String, dynamic>> pullResponses = [];

  @override
  bool get authenticated => true;

  @override
  String get label => 'Fake sync transport';

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async =>
      true;

  @override
  Future<Map<String, dynamic>> pull(
    int cursor, {
    required String deviceId,
  }) async => pullResponses.isEmpty
      ? {'cursor': cursor, 'hasMore': false, 'changes': <Object>[]}
      : pullResponses.removeAt(0);

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async {
    pushCalls++;
    if (failPush) throw const SocketException('offline');
    return {
      'results': operations
          .map(
            (operation) => {
              'operationId': operation['operationId'],
              'status': 'APPLIED',
              'serverVersion': (operation['baseVersion'] as int) + 1,
            },
          )
          .toList(),
    };
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  test('perubahan perangkat A muncul di perangkat B melalui backend', () async {
    final server = SipBumilServer(
      databasePath: ':memory:',
      secret: 'integration-test-secret',
    );
    final httpServer = await shelf_io.serve(
      server.handler,
      InternetAddress.loopbackIPv4,
      0,
    );
    final dbA = AppDatabase.forTesting(NativeDatabase.memory());
    final dbB = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(() async {
      await dbA.close();
      await dbB.close();
      await httpServer.close(force: true);
      server.close();
    });
    final repoA = AppRepository(dbA, passwordIterations: 100);
    final repoB = AppRepository(dbB, passwordIterations: 100);
    await repoA.seed();
    await repoB.seed();
    final apiA = BackendApiClient(
      baseUrl: 'http://127.0.0.1:${httpServer.port}',
    );
    final apiB = BackendApiClient(
      baseUrl: 'http://127.0.0.1:${httpServer.port}',
    );
    final syncA = SyncService(dbA, apiA);
    final syncB = SyncService(dbB, apiB);
    await apiA.login(
      email: 'ibu@sipbumil.id',
      password: 'demo123',
      deviceId: await syncA.deviceId(),
    );
    await apiB.login(
      email: 'ibu@sipbumil.id',
      password: 'demo123',
      deviceId: await syncB.deviceId(),
    );
    final mother = (await repoA.login('ibu@sipbumil.id', 'demo123'))!;
    final midwife = (await dbA.select(dbA.users).get()).firstWhere(
      (u) => u.role == 'BIDAN',
    );
    final targetDay = DateTime.now().add(const Duration(days: 40));
    await repoA.addAppointment(
      actor: mother,
      motherId: mother.id,
      midwifeId: midwife.id,
      at: DateTime(targetDay.year, targetDay.month, targetDay.day, 10),
      purpose: 'Kontrol lintas perangkat',
    );
    final first = await syncA.synchronize(mother.email, mother.role);
    final second = await syncB.synchronize(mother.email, mother.role);
    expect(first.pushed, greaterThan(0));
    expect(second.pulled, greaterThan(0));
    expect(
      (await dbB.select(dbB.appointments).get()).where(
        (a) => a.purpose == 'Kontrol lintas perangkat',
      ),
      isNotEmpty,
    );
  });

  test(
    'kegagalan jaringan memakai backoff dan tidak menghilangkan outbox',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final transport = _FakeSyncTransport()..failPush = true;
      final repository = AppRepository(database, passwordIterations: 100);
      final sync = SyncService(database, transport);
      addTearDown(database.close);
      await repository.seed();
      final mother = (await repository.login('ibu@sipbumil.id', 'demo123'))!;

      await expectLater(
        sync.synchronize(mother.email, mother.role),
        throwsA(isA<SocketException>()),
      );
      final failed = await database.select(database.syncQueue).get();
      expect(failed, isNotEmpty);
      expect(failed.every((item) => item.status == 'FAILED'), isTrue);
      expect(failed.every((item) => item.attempts == 1), isTrue);
      expect(failed.every((item) => item.nextRetryAt != null), isTrue);
      expect(await sync.pendingCount(), failed.length);

      transport.failPush = false;
      await sync.synchronize(mother.email, mother.role);
      expect(transport.pushCalls, 1, reason: 'Backoff belum jatuh tempo.');
      expect(await sync.pendingCount(), failed.length);
    },
  );

  test(
    'cursor pull tidak maju jika perubahan lokal gagal diterapkan',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final transport = _FakeSyncTransport()
        ..pullResponses = [
          {
            'cursor': 9,
            'hasMore': false,
            'changes': [
              {
                'entityType': 'future_entity',
                'entityKey':
                    'future_entity:00000000-0000-4000-8000-000000000001',
                'version': 1,
                'payload': <String, Object?>{},
                'deletedAt': null,
              },
            ],
          },
        ];
      final repository = AppRepository(database, passwordIterations: 100);
      final sync = SyncService(database, transport);
      addTearDown(database.close);
      await repository.seed();
      final mother = (await repository.login('ibu@sipbumil.id', 'demo123'))!;

      await expectLater(
        sync.synchronize(mother.email, mother.role),
        throwsA(isA<SyncException>()),
      );
      final cursor = await (database.select(
        database.syncStates,
      )..where((row) => row.key.equals('cursor'))).getSingleOrNull();
      expect(
        cursor,
        isNull,
        reason: 'Cursor harus rollback bersama perubahan.',
      );
    },
  );

  test('tombstone server melakukan soft delete pada cache Drift', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = AppRepository(database, passwordIterations: 100);
    final transport = _FakeSyncTransport();
    final sync = SyncService(database, transport);
    addTearDown(database.close);
    await repository.seed();
    final admin = (await repository.login('admin@sipbumil.id', 'demo123'))!;
    final article = (await database.select(database.articles).get()).first;
    const key = 'article:00000000-0000-4000-8000-000000000099';
    await database
        .into(database.remoteIdentities)
        .insert(
          RemoteIdentitiesCompanion.insert(
            entityType: 'article',
            localId: article.id,
            entityKey: key,
            serverVersion: const Value(1),
          ),
        );
    transport.pullResponses = [
      {
        'cursor': 12,
        'hasMore': false,
        'changes': [
          {
            'entityType': 'article',
            'entityKey': key,
            'version': 3,
            'payload': {
              'title': article.title,
              'summary': article.summary,
              'content': article.content,
              'trimester': article.trimester,
              'author': article.author,
              'publishedAt': article.publishedAt.toUtc().toIso8601String(),
              'isActive': false,
              'deletedAt': DateTime.now().toUtc().toIso8601String(),
            },
            'deletedAt': DateTime.now().toUtc().toIso8601String(),
          },
        ],
      },
    ];

    await sync.synchronize(admin.email, admin.role);
    final deleted = await (database.select(
      database.articles,
    )..where((row) => row.id.equals(article.id))).getSingle();
    expect(deleted.isActive, isFalse);
    expect(deleted.deletedAt, isNotNull);
    expect(deleted.isDeleted, isTrue);
    final cursor = await (database.select(
      database.syncStates,
    )..where((row) => row.key.equals('cursor'))).getSingle();
    expect(cursor.value, '12');
  });
}
