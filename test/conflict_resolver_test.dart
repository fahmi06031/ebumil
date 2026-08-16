import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/local_data_source.dart';
import 'package:sip_bumil_flutter/services/conflict_resolver.dart';

Future<void> _insertConflict(
  AppDatabase database, {
  required String operationId,
  required String entityType,
  int serverVersion = 3,
}) async {
  await database
      .into(database.syncQueue)
      .insert(
        SyncQueueCompanion.insert(
          operationId: operationId,
          entityType: entityType,
          entityKey: '$entityType:key',
          payload: '{"source":"local"}',
          status: const Value('CONFLICT'),
        ),
      );
  await database
      .into(database.syncConflicts)
      .insert(
        SyncConflictsCompanion.insert(
          operationId: operationId,
          entityType: entityType,
          entityKey: '$entityType:key',
          localPayload: '{"source":"local"}',
          serverPayload: const Value('{"source":"server"}'),
          serverVersion: Value(serverVersion),
        ),
      );
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('ConflictResolver tidak menimpa profil dan data medis otomatis', () {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final resolver = ConflictResolver(LocalDataSource(database));
    addTearDown(database.close);

    for (final type in ['user', 'checkup', 'anc', 'referral', 'postpartum']) {
      expect(resolver.strategyFor(type), ConflictStrategy.manual);
    }
    for (final type in ['message', 'notification', 'thread']) {
      expect(resolver.strategyFor(type), ConflictStrategy.serverWins);
    }
    expect(resolver.strategyFor('appointment'), ConflictStrategy.manual);
    expect(resolver.strategyFor('article'), ConflictStrategy.manual);
  });

  test(
    'ConflictResolver hanya menerapkan konflik medis setelah keputusan eksplisit',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final resolver = ConflictResolver(LocalDataSource(database));
      addTearDown(database.close);
      await _insertConflict(
        database,
        operationId: 'medical-conflict',
        entityType: 'checkup',
      );
      var applied = false;

      expect(
        await resolver.resolveServerWins(
          'medical-conflict',
          applyServerPayload: () async => applied = true,
        ),
        isFalse,
      );
      expect(applied, isFalse);

      final resolved = await resolver.resolveServerExplicit(
        'medical-conflict',
        applyServerPayload: () async => applied = true,
      );

      final queue = await database.select(database.syncQueue).getSingle();
      final conflict = await database
          .select(database.syncConflicts)
          .getSingle();
      expect(resolved, isTrue);
      expect(applied, isTrue);
      expect(queue.status, 'SUPERSEDED');
      expect(conflict.resolution, 'SERVER_WINS');
    },
  );

  test(
    'ConflictResolver hanya retry konflik manual dari aksi pengguna',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final resolver = ConflictResolver(LocalDataSource(database));
      addTearDown(database.close);
      await _insertConflict(
        database,
        operationId: 'article-conflict',
        entityType: 'article',
        serverVersion: 8,
      );
      await _insertConflict(
        database,
        operationId: 'checkup-conflict',
        entityType: 'checkup',
        serverVersion: 5,
      );

      expect(await resolver.retryPendingManual(), 1);
      final queue = await database.select(database.syncQueue).get();
      final article = queue.firstWhere(
        (row) => row.operationId == 'article-conflict',
      );
      final checkup = queue.firstWhere(
        (row) => row.operationId == 'checkup-conflict',
      );
      expect(article.status, 'PENDING');
      expect(article.baseVersion, 8);
      expect(checkup.status, 'CONFLICT');
    },
  );
}
