import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/local_data_source.dart';
import 'package:sip_bumil_flutter/services/outbox_service.dart';
import 'package:sip_bumil_flutter/services/sync_service.dart';
import 'package:sip_bumil_flutter/services/sync_transport.dart';

const _articleRemoteId = '123e4567-e89b-42d3-a456-426614174000';

class _MetadataTransport implements SyncTransport {
  @override
  bool get authenticated => true;

  @override
  String get label => 'Metadata transport';

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async =>
      true;

  @override
  Future<Map<String, dynamic>> pull(
    int cursor, {
    required String deviceId,
  }) async => cursor > 0
      ? {'cursor': cursor, 'hasMore': false, 'changes': <Object>[]}
      : {
          'cursor': 1,
          'hasMore': false,
          'changes': [
            {
              'entityType': 'article',
              'entityKey': 'article:$_articleRemoteId',
              'version': 1,
              'payload': {
                'title': 'Artikel server',
                'summary': 'Ringkasan',
                'content': 'Isi artikel',
                'trimester': 'SEMUA',
                'author': 'Admin',
                'publishedAt': DateTime(2026, 8, 8).toIso8601String(),
                'isActive': true,
              },
            },
          ],
        };

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async => {'results': <Object>[]};
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('schema Drift menyediakan remoteId dan syncStatus', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(database.close);
    const tables = [
      'users',
      'pregnancies',
      'pregnancy_assignments',
      'appointments',
      'checkups',
      'articles',
      'notifications',
      'chat_threads',
      'messages',
      'anc_schedules',
      'referrals',
      'postpartum_follow_ups',
      'activity_logs',
      'app_settings',
    ];

    for (final table in tables) {
      final columns = await database
          .customSelect('PRAGMA table_info($table)')
          .get();
      expect(
        columns.map((row) => row.read<String>('name')),
        containsAll([
          'remote_id',
          'sync_status',
          'local_version',
          'server_version',
          'last_synced_at',
          'sync_error',
          'is_deleted',
          'operation_id',
        ]),
        reason: table,
      );
      final syncStatus = columns.singleWhere(
        (row) => row.read<String>('name') == 'sync_status',
      );
      expect(syncStatus.data['dflt_value'], "'LOCAL_ONLY'", reason: table);
    }
  });

  test(
    'OutboxService menetapkan remoteId UUID yang stabil pada data lokal',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final local = LocalDataSource(database);
      final outbox = OutboxService(local);
      addTearDown(database.close);
      final articleId = await database
          .into(database.articles)
          .insert(
            ArticlesCompanion.insert(
              title: 'Lokal',
              summary: 'Ringkas',
              content: 'Isi',
              trimester: 'SEMUA',
              author: 'Admin',
              publishedAt: DateTime(2026, 8, 8),
            ),
          );

      expect(
        (await database.select(database.articles).getSingle()).syncStatus,
        'LOCAL_ONLY',
      );

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {'title': 'Lokal', 'deletedAt': null},
      );
      final article = await (database.select(
        database.articles,
      )..where((row) => row.id.equals(articleId))).getSingle();
      final identity = await database
          .select(database.remoteIdentities)
          .getSingle();
      final queued = await database.select(database.syncQueue).getSingle();

      expect(article.remoteId, isNotNull);
      expect(article.syncStatus, 'PENDING_CREATE');
      expect(article.localVersion, 1);
      expect(article.serverVersion, 0);
      expect(article.lastSyncedAt, isNull);
      expect(article.syncError, isNull);
      expect(article.isDeleted, isFalse);
      expect(article.operationId, queued.operationId);
      expect(identity.entityKey, 'article:${article.remoteId}');

      final due = await outbox.dueOperations();
      await outbox.markProcessing(due);
      expect(
        (await database.select(database.articles).getSingle()).syncStatus,
        'SYNCING',
      );
      await outbox.markFailed(
        due.single,
        'token=abc password=rahasia koneksi gagal',
      );
      final failed = await database.select(database.articles).getSingle();
      expect(failed.syncStatus, 'FAILED');
      expect(failed.syncError, contains('token=[REDACTED]'));
      expect(failed.syncError, isNot(contains('rahasia')));
      await outbox.markProcessing(due);
      expect(
        (await database.select(database.articles).getSingle()).syncError,
        isNull,
      );
      await outbox.markApplied(due.single);
      final synced = await database.select(database.articles).getSingle();
      expect(synced.syncStatus, 'SYNCED');
      expect(synced.lastSyncedAt, isNotNull);

      await (database.update(database.remoteIdentities)
            ..where((row) => row.id.equals(identity.id)))
          .write(const RemoteIdentitiesCompanion(serverVersion: Value(1)));
      await local.writeServerVersion('article', articleId, 1);

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {'title': 'Lokal diperbarui', 'deletedAt': null},
      );
      final updated = await database.select(database.articles).getSingle();
      final latestOperation =
          (await database.select(database.syncQueue).get()).last;
      expect(updated.localVersion, 2);
      expect(updated.syncStatus, 'PENDING_UPDATE');
      expect(jsonDecode(latestOperation.payload)['localVersion'], 2);

      await outbox.markConflict(latestOperation, serverVersion: 7);
      final conflicted = await database.select(database.articles).getSingle();
      final mapped = await database
          .select(database.remoteIdentities)
          .getSingle();
      expect(conflicted.serverVersion, 7);
      expect(conflicted.syncStatus, 'CONFLICT');
      expect(conflicted.syncError, 'VERSION_CONFLICT');
      expect(mapped.serverVersion, 7);

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {
          'title': 'Lokal diperbarui',
          'deletedAt': DateTime(2026, 8, 9).toIso8601String(),
        },
      );
      final tombstone = await database.select(database.articles).getSingle();
      final deleteOperation =
          (await database.select(database.syncQueue).get()).last;
      expect(tombstone.isDeleted, isTrue);
      expect(tombstone.syncStatus, 'PENDING_DELETE');
      expect(deleteOperation.operation, 'DELETE');
    },
  );

  test('pull server menyimpan UUID server ke remoteId Drift', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final sync = SyncService(database, _MetadataTransport());
    addTearDown(database.close);

    final result = await sync.synchronize('admin@sipbumil.id', 'ADMIN');
    final article = await database.select(database.articles).getSingle();
    expect(result.pulled, 1);
    expect(article.remoteId, _articleRemoteId);
    expect(article.syncStatus, 'SYNCED');
    expect(article.localVersion, 1);
    expect(article.serverVersion, 1);
    expect(article.lastSyncedAt, isNotNull);
    expect(article.syncError, isNull);
    expect(article.isDeleted, isFalse);
  });
}
