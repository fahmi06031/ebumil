import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/local_data_source.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'LocalDataSource menyimpan state dan identitas perangkat stabil',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final local = LocalDataSource(database);
      addTearDown(database.close);

      var generated = 0;
      final first = await local.getOrCreateDeviceId(
        () => 'device-${++generated}',
      );
      final second = await local.getOrCreateDeviceId(
        () => 'device-${++generated}',
      );

      expect(first, 'device-1');
      expect(second, first);
      expect(generated, 1);
      await local.writeSyncState('cursor', '42');
      expect(await local.readSyncState('cursor'), '42');
    },
  );

  test(
    'LocalDataSource memulihkan outbox dan memilih operasi jatuh tempo',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final local = LocalDataSource(database);
      addTearDown(database.close);

      await database
          .into(database.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              operationId: 'operation-1',
              entityType: 'appointment',
              entityKey: 'appointment:1',
              payload: '{}',
              status: const Value('PROCESSING'),
            ),
          );

      await local.recoverInterruptedOperations();
      final due = await local.dueOperations(
        now: DateTime.now(),
        maxAttempts: 8,
      );
      expect(due, hasLength(1));
      expect(due.single.status, 'PENDING');

      await local.markProcessing(due);
      final processing = await database.select(database.syncQueue).getSingle();
      expect(processing.status, 'PROCESSING');
      expect(processing.attempts, 1);
      expect(await local.pendingOperationCount(), 1);
    },
  );
}
