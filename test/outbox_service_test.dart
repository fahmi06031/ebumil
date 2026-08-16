import 'dart:convert';

import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/app_database.dart';
import 'package:sip_bumil_flutter/data/local_data_source.dart';
import 'package:sip_bumil_flutter/services/outbox_service.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'OutboxService menggabungkan perubahan pending entitas yang sama',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final outbox = OutboxService(LocalDataSource(database));
      addTearDown(database.close);
      final articleId = await database
          .into(database.articles)
          .insert(
            ArticlesCompanion.insert(
              title: 'Versi satu',
              summary: 'Ringkasan',
              content: 'Isi',
              trimester: 'SEMUA',
              author: 'Admin',
              publishedAt: DateTime(2026, 8, 8),
            ),
          );

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {'title': 'Versi satu', 'deletedAt': null},
      );
      final original = await database.select(database.syncQueue).getSingle();
      expect(
        original.operationId,
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            caseSensitive: false,
          ),
        ),
      );

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {'title': 'Versi satu', 'deletedAt': null},
      );
      expect(await database.select(database.syncQueue).get(), hasLength(1));
      expect(
        (await database.select(database.articles).getSingle()).localVersion,
        1,
      );

      await outbox.enqueueSnapshot(
        entityType: 'article',
        localId: articleId,
        ownerEmail: null,
        payload: {'title': 'Versi dua', 'deletedAt': null},
      );
      final queue = await database.select(database.syncQueue).get();

      expect(queue, hasLength(1));
      expect(queue.single.operationId, original.operationId);
      expect(jsonDecode(queue.single.payload)['title'], 'Versi dua');
      expect(jsonDecode(queue.single.payload)['localVersion'], 2);
      expect(
        (await database.select(database.articles).getSingle()).syncStatus,
        'PENDING_CREATE',
      );
      await expectLater(
        database
            .into(database.syncQueue)
            .insert(
              SyncQueueCompanion.insert(
                operationId: original.operationId,
                entityType: 'article',
                entityKey: 'article:duplikat',
                payload: '{}',
              ),
            ),
        throwsA(anything),
      );
    },
  );

  test(
    'OutboxService memberi backoff lalu mematikan operasi batas retry',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final outbox = OutboxService(LocalDataSource(database), maxAttempts: 2);
      addTearDown(database.close);

      await database
          .into(database.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              operationId: 'retry-operation',
              entityType: 'appointment',
              entityKey: 'appointment:retry',
              payload: '{}',
              attempts: const Value(1),
            ),
          );
      final operation = await database.select(database.syncQueue).getSingle();
      await outbox.markFailed(operation, 'server unavailable');
      final failed = await database.select(database.syncQueue).getSingle();

      expect(failed.status, 'DEAD');
      expect(failed.nextRetryAt, isNull);
      expect(failed.lastError, 'server unavailable');
    },
  );

  test(
    'OutboxService memakai exponential backoff dan menyamarkan secret',
    () async {
      final database = AppDatabase.forTesting(NativeDatabase.memory());
      final local = LocalDataSource(database);
      final outbox = OutboxService(local);
      addTearDown(database.close);
      await database
          .into(database.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              operationId: 'backoff-operation',
              entityType: 'article',
              entityKey: 'article:backoff',
              payload: '{}',
            ),
          );

      final firstPending = await database
          .select(database.syncQueue)
          .getSingle();
      final firstStartedAt = DateTime.now();
      await outbox.markProcessing([firstPending]);
      await outbox.markFailed(
        firstPending,
        'token=abc password=rahasia jaringan gagal',
      );
      final firstFailed = await database.select(database.syncQueue).getSingle();
      expect(firstFailed.status, 'FAILED');
      expect(firstFailed.attempts, 1);
      expect(firstFailed.lastError, contains('token=[REDACTED]'));
      expect(firstFailed.lastError, isNot(contains('rahasia')));
      final firstDelay = firstFailed.nextRetryAt!
          .difference(firstStartedAt)
          .inMilliseconds;
      expect(firstDelay, inInclusiveRange(1000, 2100));

      final secondStartedAt = DateTime.now();
      await outbox.markProcessing([firstFailed]);
      await outbox.markFailed(firstFailed, 'server unavailable');
      final secondFailed = await database
          .select(database.syncQueue)
          .getSingle();
      expect(secondFailed.attempts, 2);
      final secondDelay = secondFailed.nextRetryAt!
          .difference(secondStartedAt)
          .inMilliseconds;
      expect(secondDelay, inInclusiveRange(3000, 4100));
      expect(secondDelay - firstDelay, greaterThanOrEqualTo(1900));
    },
  );

  test('OutboxService menandai tombstone sebagai pending delete', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final outbox = OutboxService(LocalDataSource(database));
    addTearDown(database.close);
    final articleId = await database
        .into(database.articles)
        .insert(
          ArticlesCompanion.insert(
            title: 'Dihapus',
            summary: 'Ringkasan',
            content: 'Isi',
            trimester: 'SEMUA',
            author: 'Admin',
            publishedAt: DateTime(2026, 8, 8),
          ),
        );

    await outbox.enqueueSnapshot(
      entityType: 'article',
      localId: articleId,
      ownerEmail: null,
      payload: {
        'title': 'Dihapus',
        'deletedAt': DateTime(2026, 8, 9).toIso8601String(),
      },
    );

    final article = await database.select(database.articles).getSingle();
    final operation = await database.select(database.syncQueue).getSingle();
    expect(article.syncStatus, 'PENDING_DELETE');
    expect(article.isDeleted, isTrue);
    expect(operation.operation, 'DELETE');
  });

  test('OutboxService menyimpan konflik tanpa menimpa payload', () async {
    final database = AppDatabase.forTesting(NativeDatabase.memory());
    final outbox = OutboxService(LocalDataSource(database));
    addTearDown(database.close);

    await database
        .into(database.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            operationId: 'conflict-operation',
            entityType: 'article',
            entityKey: 'article:conflict',
            payload: '{"title":"lokal"}',
          ),
        );
    final operation = await database.select(database.syncQueue).getSingle();
    await outbox.markConflict(
      operation,
      serverPayload: '{"title":"server"}',
      serverVersion: 4,
    );

    expect(await outbox.conflictCount(), 1);
    expect(
      (await database.select(database.syncQueue).getSingle()).status,
      'CONFLICT',
    );

    final conflict = await database.select(database.syncConflicts).getSingle();
    expect(conflict.serverVersion, 4);
    expect(conflict.serverPayload, '{"title":"server"}');
    expect(conflict.resolution, 'PENDING');
  });
}
