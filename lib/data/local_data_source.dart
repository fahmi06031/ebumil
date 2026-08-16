import 'package:drift/drift.dart';

import 'app_database.dart';

/// Sumber data lokal untuk cache dan metadata sinkronisasi.
///
/// Drift tetap menjadi tempat aplikasi membaca dan menulis data saat offline.
/// Kelas ini memusatkan operasi infrastruktur sinkronisasi agar service tidak
/// perlu mengulang query antrean, cursor, dan identitas perangkat.
class LocalDataSource {
  const LocalDataSource(this.database);

  final AppDatabase database;

  Future<T> transaction<T>(Future<T> Function() action) =>
      database.transaction(action);

  Future<String?> readSyncState(String key) async => (await (database.select(
    database.syncStates,
  )..where((row) => row.key.equals(key))).getSingleOrNull())?.value;

  Future<void> writeSyncState(String key, String value) => database
      .into(database.syncStates)
      .insertOnConflictUpdate(
        SyncStatesCompanion.insert(
          key: key,
          value: value,
          updatedAt: Value(DateTime.now()),
        ),
      );

  Future<String> getOrCreateDeviceId(String Function() createId) async {
    final existing = await readSyncState('device_id');
    if (existing != null && existing.isNotEmpty) return existing;

    final generated = createId();
    await writeSyncState('device_id', generated);
    return generated;
  }

  Future<int> pendingOperationCount() async =>
      (await (database.select(database.syncQueue)..where(
                (row) => row.status.isIn(['PENDING', 'PROCESSING', 'FAILED']),
              ))
              .get())
          .length;

  Future<int> pendingConflictCount() async => (await (database.select(
    database.syncConflicts,
  )..where((row) => row.resolution.equals('PENDING'))).get()).length;

  /// Mengembalikan operasi yang terputus saat aplikasi ditutup ke antrean.
  /// Pengiriman ulang aman karena server menyimpan operation ID secara
  /// idempoten.
  Future<void> recoverInterruptedOperations() =>
      (database.update(database.syncQueue)
            ..where((row) => row.status.equals('PROCESSING')))
          .write(const SyncQueueCompanion(status: Value('PENDING')));

  Future<List<SyncQueueData>> dueOperations({
    required DateTime now,
    required int maxAttempts,
    int limit = 200,
  }) =>
      (database.select(database.syncQueue)
            ..where(
              (row) =>
                  (row.status.equals('PENDING') |
                      (row.status.equals('FAILED') &
                          (row.nextRetryAt.isNull() |
                              row.nextRetryAt.isSmallerOrEqualValue(now)))) &
                  row.attempts.isSmallerThanValue(maxAttempts),
            )
            ..orderBy([(row) => OrderingTerm.asc(row.id)])
            ..limit(limit))
          .get();

  Future<void> markProcessing(Iterable<SyncQueueData> operations) =>
      transaction(() async {
        for (final operation in operations) {
          await (database.update(
            database.syncQueue,
          )..where((row) => row.id.equals(operation.id))).write(
            SyncQueueCompanion(
              status: const Value('PROCESSING'),
              attempts: Value(operation.attempts + 1),
              lastError: const Value(null),
              nextRetryAt: const Value(null),
            ),
          );
        }
      });

  Future<String?> readRemoteId(String entityType, int localId) async {
    final table = _tableForEntityType(entityType);
    final info = _tableInfoForEntityType(entityType);
    if (table == null || info == null) return null;
    final row = await database
        .customSelect(
          'SELECT remote_id FROM $table WHERE id = ? LIMIT 1',
          variables: [Variable.withInt(localId)],
          readsFrom: {info},
        )
        .getSingleOrNull();
    return row?.readNullable<String>('remote_id');
  }

  Future<void> writeRemoteId(
    String entityType,
    int localId,
    String remoteId,
  ) async {
    if (!_isUuid(remoteId)) return;
    final table = _tableForEntityType(entityType);
    final info = _tableInfoForEntityType(entityType);
    if (table == null || info == null) return;
    await database.customUpdate(
      'UPDATE $table SET remote_id = ? WHERE id = ?',
      variables: [Variable.withString(remoteId), Variable.withInt(localId)],
      updates: {info},
    );
  }

  Future<String?> readEntitySyncStatus(String entityType, int localId) async {
    final table = _tableForEntityType(entityType);
    final info = _tableInfoForEntityType(entityType);
    if (table == null || info == null) return null;
    final row = await database
        .customSelect(
          'SELECT sync_status FROM $table WHERE id = ? LIMIT 1',
          variables: [Variable.withInt(localId)],
          readsFrom: {info},
        )
        .getSingleOrNull();
    return row?.readNullable<String>('sync_status');
  }

  Future<void> writeEntitySyncStatus(
    String entityType,
    int localId,
    String status,
  ) async {
    const allowed = {
      'LOCAL_ONLY',
      'PENDING_CREATE',
      'PENDING_UPDATE',
      'PENDING_DELETE',
      'PENDING',
      'SYNCING',
      'SYNCED',
      'CONFLICT',
      'FAILED',
    };
    if (!allowed.contains(status)) {
      throw ArgumentError.value(status, 'status', 'Status sync tidak valid.');
    }
    final table = _tableForEntityType(entityType);
    final info = _tableInfoForEntityType(entityType);
    if (table == null || info == null) return;
    await database.customUpdate(
      'UPDATE $table SET sync_status = ? WHERE id = ?',
      variables: [Variable.withString(status), Variable.withInt(localId)],
      updates: {info},
    );
  }

  Future<int?> readLocalVersion(String entityType, int localId) async {
    final table = _tableForEntityType(entityType);
    if (table == null) return null;
    final row = await database
        .customSelect(
          'SELECT local_version FROM $table WHERE id = ? LIMIT 1',
          variables: [Variable.withInt(localId)],
          readsFrom: {_tableInfoForEntityType(entityType)!},
        )
        .getSingleOrNull();
    return row?.read<int>('local_version');
  }

  Future<int> incrementLocalVersion(String entityType, int localId) async {
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) {
      throw ArgumentError.value(
        entityType,
        'entityType',
        'Entitas tidak mendukung localVersion.',
      );
    }
    final updated = await database.customUpdate(
      'UPDATE $table SET local_version = local_version + 1 WHERE id = ?',
      variables: [Variable.withInt(localId)],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
    if (updated != 1) {
      throw StateError('Entitas lokal $entityType/$localId tidak ditemukan.');
    }
    return (await readLocalVersion(entityType, localId))!;
  }

  Future<int?> readServerVersion(String entityType, int localId) async {
    final table = _tableForEntityType(entityType);
    if (table == null) return null;
    final row = await database
        .customSelect(
          'SELECT server_version FROM $table WHERE id = ? LIMIT 1',
          variables: [Variable.withInt(localId)],
          readsFrom: {_tableInfoForEntityType(entityType)!},
        )
        .getSingleOrNull();
    return row?.read<int>('server_version');
  }

  Future<void> writeServerVersion(
    String entityType,
    int localId,
    int version,
  ) async {
    if (version < 0) {
      throw ArgumentError.value(
        version,
        'version',
        'Versi tidak boleh negatif.',
      );
    }
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) return;
    await database.customUpdate(
      'UPDATE $table SET server_version = ? WHERE id = ?',
      variables: [Variable.withInt(version), Variable.withInt(localId)],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> writeLastSyncedAt(
    String entityType,
    int localId,
    DateTime syncedAt,
  ) async {
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) return;
    await database.customUpdate(
      'UPDATE $table SET last_synced_at = ? WHERE id = ?',
      variables: [
        Variable<DateTime>(syncedAt.toUtc()),
        Variable.withInt(localId),
      ],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> writeEntitySyncError(
    String entityType,
    int localId,
    String? error,
  ) async {
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) return;
    if (error == null) {
      await database.customUpdate(
        'UPDATE $table SET sync_error = NULL WHERE id = ?',
        variables: [Variable.withInt(localId)],
        updates: {tableInfo},
        updateKind: UpdateKind.update,
      );
      return;
    }
    final sanitized = _sanitizeSyncError(error);
    await database.customUpdate(
      'UPDATE $table SET sync_error = ? WHERE id = ?',
      variables: [Variable.withString(sanitized), Variable.withInt(localId)],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> writeEntityDeleted(
    String entityType,
    int localId,
    bool isDeleted,
  ) async {
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) return;
    await database.customUpdate(
      'UPDATE $table SET is_deleted = ? WHERE id = ?',
      variables: [Variable<bool>(isDeleted), Variable.withInt(localId)],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
  }

  Future<void> writeEntityOperationId(
    String entityType,
    int localId,
    String? operationId,
  ) async {
    final table = _tableForEntityType(entityType);
    final tableInfo = _tableInfoForEntityType(entityType);
    if (table == null || tableInfo == null) return;
    if (operationId == null) {
      await database.customUpdate(
        'UPDATE $table SET operation_id = NULL WHERE id = ?',
        variables: [Variable.withInt(localId)],
        updates: {tableInfo},
        updateKind: UpdateKind.update,
      );
      return;
    }
    await database.customUpdate(
      'UPDATE $table SET operation_id = ? WHERE id = ?',
      variables: [Variable.withString(operationId), Variable.withInt(localId)],
      updates: {tableInfo},
      updateKind: UpdateKind.update,
    );
  }

  String _sanitizeSyncError(String error) {
    var value = error.replaceAllMapped(
      RegExp(
        r'(authorization|token|password|secret|api[_-]?key)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=[REDACTED]',
    );
    value = value.replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
      '[REDACTED_JWT]',
    );
    return value.length > 300 ? value.substring(0, 300) : value;
  }

  String? _tableForEntityType(String entityType) => switch (entityType) {
    'user' => 'users',
    'pregnancy' => 'pregnancies',
    'assignment' => 'pregnancy_assignments',
    'appointment' => 'appointments',
    'checkup' => 'checkups',
    'article' => 'articles',
    'message' => 'messages',
    'notification' => 'notifications',
    'thread' => 'chat_threads',
    'anc' => 'anc_schedules',
    'referral' => 'referrals',
    'postpartum' => 'postpartum_follow_ups',
    'activity' => 'activity_logs',
    'setting' => 'app_settings',
    _ => null,
  };

  TableInfo<Table, Object?>? _tableInfoForEntityType(String entityType) =>
      switch (entityType) {
        'user' => database.users,
        'pregnancy' => database.pregnancies,
        'assignment' => database.pregnancyAssignments,
        'appointment' => database.appointments,
        'checkup' => database.checkups,
        'article' => database.articles,
        'message' => database.messages,
        'notification' => database.notifications,
        'thread' => database.chatThreads,
        'anc' => database.ancSchedules,
        'referral' => database.referrals,
        'postpartum' => database.postpartumFollowUps,
        'activity' => database.activityLogs,
        'setting' => database.appSettings,
        _ => null,
      };

  String? remoteIdFromEntityKey(String entityKey) {
    final candidate = entityKey.split(':').last;
    return _isUuid(candidate) ? candidate : null;
  }

  bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);
}
