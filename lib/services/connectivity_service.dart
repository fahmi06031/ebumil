import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/remote_data_source.dart';

enum ConnectivityStatus { unknown, offline, networkAvailable, backendReachable }

class ConnectivitySnapshot {
  const ConnectivitySnapshot({
    required this.status,
    required this.interfaces,
    required this.checkedAt,
  });

  const ConnectivitySnapshot.initial()
    : status = ConnectivityStatus.unknown,
      interfaces = const <ConnectivityResult>[],
      checkedAt = null;

  final ConnectivityStatus status;
  final List<ConnectivityResult> interfaces;
  final DateTime? checkedAt;

  bool get hasNetwork =>
      status == ConnectivityStatus.networkAvailable ||
      status == ConnectivityStatus.backendReachable;
  bool get canSync => status == ConnectivityStatus.backendReachable;
}

typedef NetworkProbe = Future<List<ConnectivityResult>> Function();

/// Memantau antarmuka jaringan sekaligus memastikan backend sync dapat
/// dijangkau. Keberadaan Wi-Fi/data seluler saja tidak dianggap online.
class ConnectivityService with WidgetsBindingObserver {
  ConnectivityService(
    this.remote, {
    NetworkProbe? networkProbe,
    Stream<List<ConnectivityResult>>? networkChanges,
    this.observeLifecycle = true,
  }) : _networkProbe =
           networkProbe ??
           (kIsWeb ? _webNetworkProbe : Connectivity().checkConnectivity),
       _networkChanges =
           networkChanges ??
           (kIsWeb
               ? Stream<List<ConnectivityResult>>.periodic(
                   const Duration(seconds: 10),
                   (_) => const [ConnectivityResult.other],
                 )
               : Connectivity().onConnectivityChanged);

  static Future<List<ConnectivityResult>> _webNetworkProbe() async => const [
    ConnectivityResult.other,
  ];

  final RemoteDataSource remote;
  final NetworkProbe _networkProbe;
  final Stream<List<ConnectivityResult>> _networkChanges;
  final bool observeLifecycle;
  final _controller = StreamController<ConnectivitySnapshot>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  ConnectivitySnapshot _current = const ConnectivitySnapshot.initial();
  int _checkGeneration = 0;
  bool _started = false;

  ConnectivitySnapshot get current => _current;
  Stream<ConnectivitySnapshot> get changes => _controller.stream;

  Future<ConnectivitySnapshot> start() async {
    if (_started) return current;
    _started = true;
    if (observeLifecycle) WidgetsBinding.instance.addObserver(this);
    _subscription = _networkChanges.listen(
      (interfaces) => unawaited(_evaluate(interfaces)),
      onError: (_) =>
          _emit(const <ConnectivityResult>[], ConnectivityStatus.unknown),
    );
    return checkNow();
  }

  Future<ConnectivitySnapshot> checkNow() async {
    try {
      return await _evaluate(await _networkProbe());
    } catch (_) {
      return _emit(const <ConnectivityResult>[], ConnectivityStatus.unknown);
    }
  }

  Future<ConnectivitySnapshot> _evaluate(
    List<ConnectivityResult> interfaces,
  ) async {
    final generation = ++_checkGeneration;
    final normalized = List<ConnectivityResult>.unmodifiable(
      interfaces.toSet(),
    );
    final hasNetwork =
        normalized.isNotEmpty && !normalized.contains(ConnectivityResult.none);
    if (!hasNetwork) {
      return _emit(normalized, ConnectivityStatus.offline);
    }

    final reachable = await remote.health();
    if (generation != _checkGeneration) return current;
    return _emit(
      normalized,
      reachable
          ? ConnectivityStatus.backendReachable
          : ConnectivityStatus.networkAvailable,
    );
  }

  ConnectivitySnapshot _emit(
    List<ConnectivityResult> interfaces,
    ConnectivityStatus status,
  ) {
    final snapshot = ConnectivitySnapshot(
      status: status,
      interfaces: List<ConnectivityResult>.unmodifiable(interfaces),
      checkedAt: DateTime.now(),
    );
    final changed =
        current.status != snapshot.status ||
        !_sameInterfaces(current.interfaces, snapshot.interfaces);
    _current = snapshot;
    if (changed && !_controller.isClosed) _controller.add(snapshot);
    return snapshot;
  }

  bool _sameInterfaces(
    List<ConnectivityResult> left,
    List<ConnectivityResult> right,
  ) => left.length == right.length && left.toSet().containsAll(right);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(checkNow());
  }

  Future<void> dispose() async {
    if (observeLifecycle) WidgetsBinding.instance.removeObserver(this);
    await _subscription?.cancel();
    _subscription = null;
    _started = false;
    await _controller.close();
  }
}
