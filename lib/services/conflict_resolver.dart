import 'package:drift/drift.dart';

import '../data/app_database.dart';
import '../data/local_data_source.dart';

enum ConflictStrategy { serverWins, manual }

/// Menentukan dan menyimpan keputusan konflik secara eksplisit.
///
/// Hanya status pesan/notifikasi yang aman mengikuti server otomatis. Profil,
/// janji temu, dan seluruh data klinis menunggu keputusan eksplisit pengguna.
class ConflictResolver {
  const ConflictResolver(this.local);

  final LocalDataSource local;

  AppDatabase get _db => local.database;

  ConflictStrategy strategyFor(String entityType) => switch (entityType) {
    'message' || 'notification' || 'thread' => ConflictStrategy.serverWins,
    _ => ConflictStrategy.manual,
  };

  Future<bool> resolveServerExplicit(
    String operationId, {
    required Future<void> Function() applyServerPayload,
  }) => _resolveServer(
    operationId,
    applyServerPayload: applyServerPayload,
    requireAutomaticStrategy: false,
  );

  Future<bool> resolveServerWins(
    String operationId, {
    required Future<void> Function() applyServerPayload,
  }) => _resolveServer(
    operationId,
    applyServerPayload: applyServerPayload,
    requireAutomaticStrategy: true,
  );

  Future<bool> _resolveServer(
    String operationId, {
    required Future<void> Function() applyServerPayload,
    required bool requireAutomaticStrategy,
  }) async {
    final conflict =
        await (_db.select(_db.syncConflicts)..where(
              (row) =>
                  row.operationId.equals(operationId) &
                  row.resolution.equals('PENDING'),
            ))
            .getSingleOrNull();
    if (conflict == null ||
        (requireAutomaticStrategy &&
            strategyFor(conflict.entityType) != ConflictStrategy.serverWins) ||
        conflict.serverPayload == null ||
        conflict.serverVersion == null) {
      return false;
    }

    await local.transaction(() async {
      await applyServerPayload();
      await (_db.update(
        _db.syncQueue,
      )..where((row) => row.operationId.equals(operationId))).write(
        const SyncQueueCompanion(
          status: Value('SUPERSEDED'),
          nextRetryAt: Value(null),
        ),
      );
      await (_db.update(
        _db.syncConflicts,
      )..where((row) => row.id.equals(conflict.id))).write(
        SyncConflictsCompanion(
          resolution: const Value('SERVER_WINS'),
          resolvedAt: Value(DateTime.now()),
        ),
      );
      await _writeEntityStatus(conflict, 'SYNCED');
      await _writeEntityError(conflict, null);
    });
    return true;
  }

  Future<void> retryOneLocal(String operationId) async {
    final conflict =
        await (_db.select(_db.syncConflicts)..where(
              (row) =>
                  row.operationId.equals(operationId) &
                  row.resolution.equals('PENDING'),
            ))
            .getSingleOrNull();
    if (conflict == null) throw StateError('Konflik tidak ditemukan.');
    if (const {
      'user',
      'checkup',
      'anc',
      'referral',
      'postpartum',
    }.contains(conflict.entityType)) {
      throw StateError(
        'Data ini tidak boleh menimpa server. Gunakan versi server atau buat revisi baru.',
      );
    }
    await _retry(conflict);
  }

  /// Dipanggil dari aksi eksplisit pengguna. Hanya konflik manual yang
  /// dijadwalkan ulang; hasil medis tidak pernah dipaksa dari tombol umum.
  Future<int> retryPendingManual() async {
    final conflicts = await (_db.select(
      _db.syncConflicts,
    )..where((row) => row.resolution.equals('PENDING'))).get();
    var resolved = 0;
    await local.transaction(() async {
      for (final conflict in conflicts) {
        if (strategyFor(conflict.entityType) != ConflictStrategy.manual) {
          continue;
        }
        if (const {
          'user',
          'checkup',
          'anc',
          'referral',
          'postpartum',
        }.contains(conflict.entityType))
          continue;
        await _retry(conflict);
        resolved++;
      }
    });
    return resolved;
  }

  Future<void> _retry(SyncConflict conflict) async {
    final queued =
        await (_db.select(_db.syncQueue)
              ..where((row) => row.operationId.equals(conflict.operationId)))
            .getSingleOrNull();
    await (_db.update(
      _db.syncQueue,
    )..where((row) => row.operationId.equals(conflict.operationId))).write(
      SyncQueueCompanion(
        status: const Value('PENDING'),
        baseVersion: Value(conflict.serverVersion ?? 0),
        lastError: const Value(null),
        nextRetryAt: const Value(null),
      ),
    );
    await (_db.update(
      _db.syncConflicts,
    )..where((row) => row.id.equals(conflict.id))).write(
      SyncConflictsCompanion(
        resolution: const Value('LOCAL_RETRY'),
        resolvedAt: Value(DateTime.now()),
      ),
    );
    await _writeEntityStatus(
      conflict,
      queued?.operation == 'DELETE'
          ? 'PENDING_DELETE'
          : (conflict.serverVersion ?? 0) == 0
          ? 'PENDING_CREATE'
          : 'PENDING_UPDATE',
    );
    await _writeEntityError(conflict, null);
  }

  Future<void> _writeEntityStatus(SyncConflict conflict, String status) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(conflict.entityType) &
                  row.entityKey.equals(conflict.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await local.writeEntitySyncStatus(
        conflict.entityType,
        identity.localId,
        status,
      );
    }
  }

  Future<void> _writeEntityError(SyncConflict conflict, String? error) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(conflict.entityType) &
                  row.entityKey.equals(conflict.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await local.writeEntitySyncError(
        conflict.entityType,
        identity.localId,
        error,
      );
    }
  }
}
