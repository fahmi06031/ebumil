import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/remote_data_source.dart';
import 'package:sip_bumil_flutter/services/connectivity_service.dart';
import 'package:sip_bumil_flutter/services/sync_transport.dart';

class _HealthTransport implements SyncTransport {
  bool reachable = true;
  int healthCalls = 0;

  @override
  bool get authenticated => true;

  @override
  String get label => 'Health transport';

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async {
    healthCalls++;
    return reachable;
  }

  @override
  Future<Map<String, dynamic>> pull(int cursor, {required String deviceId}) =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) => throw UnimplementedError();
}

void main() {
  test('ConnectivityService memverifikasi jaringan dan backend', () async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    final transport = _HealthTransport();
    var interfaces = <ConnectivityResult>[ConnectivityResult.wifi];
    final service = ConnectivityService(
      RemoteDataSource(transport),
      networkProbe: () async => interfaces,
      networkChanges: changes.stream,
      observeLifecycle: false,
    );
    addTearDown(() async {
      await service.dispose();
      await changes.close();
    });

    final initial = await service.start();
    expect(initial.status, ConnectivityStatus.backendReachable);
    expect(initial.canSync, isTrue);
    expect(transport.healthCalls, 1);

    transport.reachable = false;
    final networkOnly = await service.checkNow();
    expect(networkOnly.status, ConnectivityStatus.networkAvailable);
    expect(networkOnly.hasNetwork, isTrue);
    expect(networkOnly.canSync, isFalse);

    interfaces = <ConnectivityResult>[ConnectivityResult.none];
    final offline = await service.checkNow();
    expect(offline.status, ConnectivityStatus.offline);
    expect(offline.hasNetwork, isFalse);
    expect(transport.healthCalls, 2);
  });

  test('ConnectivityService memantau perubahan antarmuka jaringan', () async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    final transport = _HealthTransport();
    final service = ConnectivityService(
      RemoteDataSource(transport),
      networkProbe: () async => [ConnectivityResult.none],
      networkChanges: changes.stream,
      observeLifecycle: false,
    );
    addTearDown(() async {
      await service.dispose();
      await changes.close();
    });

    await service.start();
    final next = service.changes.firstWhere(
      (snapshot) => snapshot.status == ConnectivityStatus.backendReachable,
    );
    changes.add([ConnectivityResult.mobile]);

    expect((await next).canSync, isTrue);
    expect(transport.healthCalls, 1);
  });
}
