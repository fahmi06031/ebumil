/// Hasil satu siklus push dan pull sinkronisasi.
class SyncResult {
  const SyncResult({
    required this.pushed,
    required this.pulled,
    required this.conflicts,
  });

  final int pushed;
  final int pulled;
  final int conflicts;
}

class SyncException implements Exception {
  const SyncException(this.message);

  final String message;

  @override
  String toString() => message;
}

class SyncConflictItem {
  const SyncConflictItem({
    required this.operationId,
    required this.entityType,
    required this.entityKey,
    required this.localPayload,
    required this.serverPayload,
    required this.serverVersion,
    required this.createdAt,
  });

  final String operationId;
  final String entityType;
  final String entityKey;
  final String localPayload;
  final String? serverPayload;
  final int? serverVersion;
  final DateTime createdAt;

  bool get isMedical =>
      const {'checkup', 'anc', 'referral', 'postpartum'}.contains(entityType);
}

/// Kontrak sinkronisasi yang digunakan oleh state/UI.
///
/// Implementasi bebas memakai Supabase atau transport pengujian, sementara
/// pemanggil tetap bekerja terhadap kontrak domain yang sama.
abstract interface class SyncRepository {
  String get transportLabel;
  bool get transportReady;

  Future<String> deviceId();
  Future<int> pendingCount();
  Future<int> conflictCount();
  Future<List<SyncConflictItem>> pendingConflicts();

  Future<SyncResult> synchronize(String actorEmail, String actorRole);

  Future<void> retryConflictsWithLocalVersion();
  Future<void> retryConflictWithLocalVersion(String operationId);
  Future<void> acceptConflictServerVersion(
    String operationId,
    String actorRole,
  );

  Future<void> registerRealtimeIdentity(
    String entityKey,
    int localId,
    int serverVersion, {
    bool syncedFromRemote = false,
  });
}
