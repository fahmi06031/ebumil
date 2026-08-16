import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/domain/repositories/sync_repository.dart';
import 'package:sip_bumil_flutter/services/connectivity_service.dart';
import 'package:sip_bumil_flutter/state/sync_status_provider.dart';

void main() {
  test('SyncStatusProvider menyimpan lifecycle dan hasil sinkronisasi', () {
    final status = SyncStatusProvider();
    addTearDown(status.dispose);

    status.updateCounts(pending: 3, conflicts: 1);
    status.begin();
    expect(status.phase, SyncPhase.syncing);
    expect(status.errorMessage, isNull);

    final completedAt = DateTime(2026, 8, 8, 20);
    status.complete(
      const SyncResult(pushed: 2, pulled: 4, conflicts: 1),
      completedAt: completedAt,
    );
    expect(status.phase, SyncPhase.synchronized);
    expect(status.lastPushed, 2);
    expect(status.lastPulled, 4);
    expect(status.lastConflictCount, 1);
    expect(status.lastSyncAt, completedAt);
  });

  test('SyncStatusProvider membedakan offline dan backend terjangkau', () {
    final status = SyncStatusProvider();
    addTearDown(status.dispose);

    status.updateConnectivity(
      ConnectivitySnapshot(
        status: ConnectivityStatus.offline,
        interfaces: const [ConnectivityResult.none],
        checkedAt: DateTime.now(),
      ),
    );
    expect(status.phase, SyncPhase.offline);
    expect(status.canSync, isFalse);

    status.updateConnectivity(
      ConnectivitySnapshot(
        status: ConnectivityStatus.backendReachable,
        interfaces: const [ConnectivityResult.wifi],
        checkedAt: DateTime.now(),
      ),
    );
    expect(status.phase, SyncPhase.idle);
    expect(status.canSync, isTrue);
  });

  test('SyncStatusProvider menyimpan kegagalan dan dapat direset', () {
    final status = SyncStatusProvider();
    addTearDown(status.dispose);

    status.unavailable('Tidak ada jaringan', pending: 5);
    expect(status.phase, SyncPhase.offline);
    expect(status.pendingOperations, 5);
    status.fail('Server gagal');
    expect(status.phase, SyncPhase.failed);
    expect(status.errorMessage, 'Server gagal');

    status.reset();
    expect(status.phase, SyncPhase.idle);
    expect(status.pendingOperations, 0);
    expect(status.errorMessage, isNull);
  });
}
