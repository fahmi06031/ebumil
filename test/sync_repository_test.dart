import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/domain/repositories/sync_repository.dart';
import 'package:sip_bumil_flutter/services/sync_service.dart';
import 'package:sip_bumil_flutter/services/sync_transport.dart';

class _RepositoryTransport implements SyncTransport {
  int pullCalls = 0;
  final List<String> pushedOperationIds = [];
  Completer<void>? pullStarted;
  Completer<void>? pullGate;

  @override
  bool get authenticated => true;

  @override
  String get label => 'Repository test';

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async =>
      true;

  @override
  Future<Map<String, dynamic>> pull(
    int cursor, {
    required String deviceId,
  }) async {
    pullCalls++;
    if (pullStarted?.isCompleted == false) pullStarted!.complete();
    await pullGate?.future;
    return {
      'cursor': cursor,
      'hasMore': false,
      'changes': <Map<String, dynamic>>[],
    };
  }

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async {
    pushedOperationIds.addAll(
      operations.map((operation) => operation['operationId'] as String),
    );
    return {
      'results': operations
          .map(
            (operation) => {
              'operationId': operation['operationId'],
              'status': 'APPLIED',
              'serverVersion': 1,
            },
          )
          .toList(),
    };
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('SyncService memenuhi kontrak SyncRepository', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final SyncRepository repository = SyncService(
      database,
      _RepositoryTransport(),
    );
    addTearDown(database.close);

    expect(repository.transportReady, isTrue);
    expect(repository.transportLabel, 'Repository test');
    expect(await repository.pendingCount(), 0);
    expect(await repository.conflictCount(), 0);

    final result = await repository.synchronize('ibu@sipbumil.id', 'IBU_HAMIL');
    expect(result.pushed, 0);
    expect(result.pulled, 0);
    expect(result.conflicts, 0);
  });

  test(
    'SyncService menggabungkan permintaan sync yang berjalan bersamaan',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final transport = _RepositoryTransport()
        ..pullStarted = Completer<void>()
        ..pullGate = Completer<void>();
      final repository = SyncService(database, transport);
      addTearDown(database.close);

      final first = repository.synchronize('IBU@SIPBUMIL.ID', 'ibu_hamil');
      await transport.pullStarted!.future;
      final second = repository.synchronize('ibu@sipbumil.id', 'IBU_HAMIL');
      transport.pullGate!.complete();

      final results = await Future.wait([first, second]);
      expect(transport.pullCalls, 1);
      expect(results[0].pulled, results[1].pulled);
    },
  );

  test('SyncService menolak identitas dan peran yang tidak valid', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final repository = SyncService(database, _RepositoryTransport());
    addTearDown(database.close);

    expect(
      () => repository.synchronize('bukan-email', 'IBU_HAMIL'),
      throwsA(isA<SyncException>()),
    );
    expect(
      () => repository.synchronize('ibu@sipbumil.id', 'SUPER_ADMIN'),
      throwsA(isA<SyncException>()),
    );
  });

  test(
    'SyncService mengirim outbox berurutan berdasarkan waktu masuk',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final transport = _RepositoryTransport();
      final repository = SyncService(database, transport);
      addTearDown(database.close);

      for (final operationId in ['operasi-1', 'operasi-2', 'operasi-3']) {
        await database
            .into(database.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                operationId: operationId,
                entityType: 'article',
                entityKey: 'article:$operationId',
                payload: '{}',
              ),
            );
      }

      final result = await repository.synchronize('admin@sipbumil.id', 'ADMIN');

      expect(transport.pushedOperationIds, [
        'operasi-1',
        'operasi-2',
        'operasi-3',
      ]);
      expect(result.pushed, 3);

      final repeated = await repository.synchronize(
        'admin@sipbumil.id',
        'ADMIN',
      );
      expect(repeated.pushed, 0);
      expect(transport.pushedOperationIds, hasLength(3));
    },
  );
}
