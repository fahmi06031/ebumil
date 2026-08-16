import 'package:flutter/foundation.dart';

import '../domain/repositories/sync_repository.dart';
import '../services/connectivity_service.dart';

enum SyncPhase { idle, offline, syncing, synchronized, failed }

/// State terfokus yang dapat diamati widget status sinkronisasi.
class SyncStatusProvider extends ChangeNotifier {
  SyncPhase phase = SyncPhase.idle;
  ConnectivitySnapshot connectivity = const ConnectivitySnapshot.initial();
  int pendingOperations = 0;
  int pendingConflicts = 0;
  int lastPushed = 0;
  int lastPulled = 0;
  int lastConflictCount = 0;
  DateTime? lastSyncAt;
  String? errorMessage;

  bool get isSyncing => phase == SyncPhase.syncing;
  bool get canSync => connectivity.canSync;

  void updateConnectivity(ConnectivitySnapshot snapshot) {
    connectivity = snapshot;
    if (!snapshot.hasNetwork && !isSyncing) {
      phase = SyncPhase.offline;
    } else if (phase == SyncPhase.offline && snapshot.hasNetwork) {
      phase = SyncPhase.idle;
    }
    notifyListeners();
  }

  void updateCounts({required int pending, required int conflicts}) {
    pendingOperations = pending;
    pendingConflicts = conflicts;
    notifyListeners();
  }

  void begin() {
    phase = SyncPhase.syncing;
    errorMessage = null;
    notifyListeners();
  }

  void complete(SyncResult result, {DateTime? completedAt}) {
    phase = SyncPhase.synchronized;
    lastPushed = result.pushed;
    lastPulled = result.pulled;
    lastConflictCount = result.conflicts;
    lastSyncAt = completedAt ?? DateTime.now();
    errorMessage = null;
    notifyListeners();
  }

  void unavailable(String message, {required int pending}) {
    phase = SyncPhase.offline;
    pendingOperations = pending;
    errorMessage = message;
    notifyListeners();
  }

  void fail(String message) {
    phase = SyncPhase.failed;
    errorMessage = message;
    notifyListeners();
  }

  void reset() {
    phase = SyncPhase.idle;
    pendingOperations = 0;
    pendingConflicts = 0;
    lastPushed = 0;
    lastPulled = 0;
    lastConflictCount = 0;
    lastSyncAt = null;
    errorMessage = null;
    notifyListeners();
  }
}
