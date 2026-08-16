import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../data/app_database.dart';
import '../data/local_data_source.dart';

/// Mengelola seluruh siklus hidup operasi lokal yang belum terkirim.
class OutboxService {
  OutboxService(this.local, {this.maxAttempts = 8});

  final LocalDataSource local;
  static const Uuid _uuid = Uuid();
  final int maxAttempts;

  AppDatabase get _db => local.database;

  Future<int> pendingCount() => local.pendingOperationCount();
  Future<int> conflictCount() => local.pendingConflictCount();
  Future<void> recoverInterrupted() async {
    final interrupted = await (_db.select(
      _db.syncQueue,
    )..where((row) => row.status.equals('PROCESSING'))).get();
    await local.recoverInterruptedOperations();
    for (final operation in interrupted) {
      await _setEntityPendingStatus(operation);
      await _setEntityError(operation, 'PROCESS_INTERRUPTED');
    }
  }

  Future<List<SyncQueueData>> dueOperations({DateTime? now, int limit = 200}) =>
      local.dueOperations(
        now: now ?? DateTime.now(),
        maxAttempts: maxAttempts,
        limit: limit,
      );

  Future<void> markProcessing(Iterable<SyncQueueData> operations) async {
    final batch = operations.toList(growable: false);
    await local.markProcessing(batch);
    for (final operation in batch) {
      await _setEntityStatus(operation, 'SYNCING');
      await _setEntityError(operation, null);
    }
  }

  Future<void> enqueueSnapshot({
    required String entityType,
    required int localId,
    required String? ownerEmail,
    required Map<String, dynamic> payload,
  }) async {
    final operation = payload['deletedAt'] == null ? 'UPSERT' : 'DELETE';
    final fingerprintSource = jsonEncode(payload);
    final fingerprint = sha256
        .convert(utf8.encode(fingerprintSource))
        .toString();
    final identity = await _identity(entityType, localId, payload);
    final stateKey = 'fingerprint:$entityType:$localId';
    final previousFingerprint = await local.readSyncState(stateKey);
    if (previousFingerprint == fingerprint) return;
    final localVersion = previousFingerprint == null
        ? (await local.readLocalVersion(entityType, localId) ?? 1)
        : await local.incrementLocalVersion(entityType, localId);
    final encoded = jsonEncode({...payload, 'localVersion': localVersion});

    final pending =
        await (_db.select(_db.syncQueue)..where(
              (row) =>
                  row.entityType.equals(entityType) &
                  row.entityKey.equals(identity.entityKey) &
                  row.status.equals('PENDING'),
            ))
            .getSingleOrNull();
    late final String operationId;
    if (pending != null) {
      operationId = pending.operationId;
      await (_db.update(
        _db.syncQueue,
      )..where((row) => row.id.equals(pending.id))).write(
        SyncQueueCompanion(
          operation: Value(operation),
          payload: Value(encoded),
          ownerEmail: Value(ownerEmail),
          status: const Value('PENDING'),
          lastError: const Value(null),
          nextRetryAt: const Value(null),
        ),
      );
    } else {
      operationId = _uuid.v4();
      await (_db.update(_db.syncQueue)..where(
            (row) =>
                row.entityType.equals(entityType) &
                row.entityKey.equals(identity.entityKey) &
                row.status.isIn(['FAILED', 'PROCESSING']),
          ))
          .write(
            const SyncQueueCompanion(
              status: Value('SUPERSEDED'),
              nextRetryAt: Value(null),
            ),
          );
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              operationId: operationId,
              entityType: entityType,
              entityKey: identity.entityKey,
              operation: Value(operation),
              payload: encoded,
              ownerEmail: Value(ownerEmail),
              baseVersion: Value(identity.serverVersion),
            ),
          );
    }
    await local.writeEntityOperationId(entityType, localId, operationId);
    await local.writeEntityDeleted(entityType, localId, operation == 'DELETE');
    await local.writeEntitySyncStatus(
      entityType,
      localId,
      operation == 'DELETE'
          ? 'PENDING_DELETE'
          : identity.serverVersion == 0
          ? 'PENDING_CREATE'
          : 'PENDING_UPDATE',
    );
    await local.writeEntitySyncError(entityType, localId, null);
    await local.writeSyncState(stateKey, fingerprint);
  }

  Future<void> markApplied(SyncQueueData operation) =>
      local.transaction(() async {
        await (_db.update(
          _db.syncQueue,
        )..where((row) => row.id.equals(operation.id))).write(
          const SyncQueueCompanion(
            status: Value('DONE'),
            lastError: Value(null),
            nextRetryAt: Value(null),
          ),
        );
        await _setEntityStatus(operation, 'SYNCED');
        await _setEntityLastSyncedAt(operation, DateTime.now());
        await _setEntityError(operation, null);
      });

  Future<void> markConflict(
    SyncQueueData operation, {
    String? serverPayload,
    int? serverVersion,
  }) => local.transaction(() async {
    await (_db.update(_db.syncQueue)
          ..where((row) => row.id.equals(operation.id)))
        .write(const SyncQueueCompanion(status: Value('CONFLICT')));
    await _db
        .into(_db.syncConflicts)
        .insert(
          SyncConflictsCompanion.insert(
            operationId: operation.operationId,
            entityType: operation.entityType,
            entityKey: operation.entityKey,
            localPayload: operation.payload,
            serverPayload: Value(serverPayload),
            serverVersion: Value(serverVersion),
          ),
        );
    await _setEntityStatus(operation, 'CONFLICT');
    await _setEntityError(operation, 'VERSION_CONFLICT');
    if (serverVersion != null) {
      await _setEntityServerVersion(operation, serverVersion);
    }
  });

  Future<void> markRejected(SyncQueueData operation, String reason) =>
      local.transaction(() async {
        await (_db.update(
          _db.syncQueue,
        )..where((row) => row.id.equals(operation.id))).write(
          SyncQueueCompanion(
            status: const Value('REJECTED'),
            lastError: Value(_safeMessage(reason)),
            nextRetryAt: const Value(null),
          ),
        );
        await _setEntityStatus(operation, 'FAILED');
        await _setEntityError(operation, reason);
      });

  Future<void> markBatchFailed(
    Iterable<SyncQueueData> operations,
    String message,
  ) => local.transaction(() async {
    for (final operation in operations) {
      await markFailed(operation, message);
    }
  });

  Future<void> markFailed(SyncQueueData operation, String message) async {
    // attempts pada objek adalah nilai sebelum markProcessing menaikkannya.
    final attempts = operation.attempts + 1;
    await (_db.update(
      _db.syncQueue,
    )..where((row) => row.id.equals(operation.id))).write(
      SyncQueueCompanion(
        status: Value(attempts >= maxAttempts ? 'DEAD' : 'FAILED'),
        lastError: Value(_safeMessage(message)),
        nextRetryAt: Value(
          attempts >= maxAttempts
              ? null
              : DateTime.now().add(_retryDelay(attempts)),
        ),
      ),
    );
    await _setEntityStatus(operation, 'FAILED');
    await _setEntityError(operation, message);
  }

  Duration _retryDelay(int attempts) {
    final exponent = attempts.clamp(1, 6);
    return Duration(seconds: 1 << exponent);
  }

  String _safeMessage(String message) {
    var sanitized = message.replaceAllMapped(
      RegExp(
        r'(authorization|token|password|secret|api[_-]?key)\s*[:=]\s*\S+',
        caseSensitive: false,
      ),
      (match) => '${match.group(1)}=[REDACTED]',
    );
    sanitized = sanitized.replaceAll(
      RegExp(r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
      '[REDACTED_JWT]',
    );
    return sanitized.length > 300 ? sanitized.substring(0, 300) : sanitized;
  }

  Future<void> _setEntityStatus(SyncQueueData operation, String status) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(operation.entityType) &
                  row.entityKey.equals(operation.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await local.writeEntitySyncStatus(
        operation.entityType,
        identity.localId,
        status,
      );
    }
  }

  Future<void> _setEntityPendingStatus(SyncQueueData operation) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(operation.entityType) &
                  row.entityKey.equals(operation.entityKey),
            ))
            .getSingleOrNull();
    if (identity == null) return;
    await local.writeEntitySyncStatus(
      operation.entityType,
      identity.localId,
      operation.operation == 'DELETE'
          ? 'PENDING_DELETE'
          : identity.serverVersion == 0
          ? 'PENDING_CREATE'
          : 'PENDING_UPDATE',
    );
  }

  Future<void> _setEntityServerVersion(
    SyncQueueData operation,
    int version,
  ) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(operation.entityType) &
                  row.entityKey.equals(operation.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await (_db.update(
        _db.remoteIdentities,
      )..where((row) => row.id.equals(identity.id))).write(
        RemoteIdentitiesCompanion(
          serverVersion: Value(version),
          updatedAt: Value(DateTime.now()),
        ),
      );
      await local.writeServerVersion(
        operation.entityType,
        identity.localId,
        version,
      );
    }
  }

  Future<void> _setEntityLastSyncedAt(
    SyncQueueData operation,
    DateTime syncedAt,
  ) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(operation.entityType) &
                  row.entityKey.equals(operation.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await local.writeLastSyncedAt(
        operation.entityType,
        identity.localId,
        syncedAt,
      );
    }
  }

  Future<void> _setEntityError(SyncQueueData operation, String? error) async {
    final identity =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(operation.entityType) &
                  row.entityKey.equals(operation.entityKey),
            ))
            .getSingleOrNull();
    if (identity != null) {
      await local.writeEntitySyncError(
        operation.entityType,
        identity.localId,
        error,
      );
    }
  }

  Future<RemoteIdentity> _identity(
    String entityType,
    int localId,
    Map<String, dynamic> payload,
  ) async {
    final existing =
        await (_db.select(_db.remoteIdentities)..where(
              (row) =>
                  row.entityType.equals(entityType) &
                  row.localId.equals(localId),
            ))
            .getSingleOrNull();
    if (existing != null) {
      final remoteId = local.remoteIdFromEntityKey(existing.entityKey);
      if (remoteId != null) {
        await local.writeRemoteId(entityType, localId, remoteId);
      }
      await local.writeServerVersion(
        entityType,
        localId,
        existing.serverVersion,
      );
      return existing;
    }

    final storedRemoteId = await local.readRemoteId(entityType, localId);
    final storedServerVersion =
        await local.readServerVersion(entityType, localId) ?? 0;
    final entityKey = storedRemoteId != null
        ? '$entityType:$storedRemoteId'
        : entityType == 'user'
        ? 'user:${payload['email']}'
        : '$entityType:${_uuid.v4()}';
    final id = await _db
        .into(_db.remoteIdentities)
        .insert(
          RemoteIdentitiesCompanion.insert(
            entityType: entityType,
            localId: localId,
            entityKey: entityKey,
            serverVersion: Value(storedServerVersion),
          ),
        );
    final remoteId = local.remoteIdFromEntityKey(entityKey);
    if (remoteId != null) {
      await local.writeRemoteId(entityType, localId, remoteId);
    }
    return (_db.select(
      _db.remoteIdentities,
    )..where((row) => row.id.equals(id))).getSingle();
  }
}
