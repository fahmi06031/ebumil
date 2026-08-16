import 'package:flutter_test/flutter_test.dart';
import 'package:sip_bumil_flutter/data/remote_data_source.dart';
import 'package:sip_bumil_flutter/services/sync_transport.dart';

class _Transport implements SyncTransport {
  Map<String, dynamic> pushResponse = {'results': <Map<String, dynamic>>[]};
  Map<String, dynamic> pullResponse = {
    'cursor': 0,
    'hasMore': false,
    'changes': <Map<String, dynamic>>[],
  };

  @override
  bool get authenticated => true;

  @override
  String get label => 'Test transport';

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async =>
      true;

  @override
  Future<Map<String, dynamic>> pull(
    int cursor, {
    required String deviceId,
  }) async => pullResponse;

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async => pushResponse;
}

void main() {
  test('RemoteDataSource meneruskan push dan memvalidasi hasil', () async {
    final transport = _Transport()
      ..pushResponse = {
        'results': [
          {'operationId': 'op-1', 'status': 'APPLIED'},
        ],
      };
    final remote = RemoteDataSource(transport);

    final response = await remote.pushOperations([
      {'operationId': 'op-1'},
    ], deviceId: 'device-1');

    expect((response['results'] as List).single['status'], 'APPLIED');
    expect(remote.authenticated, isTrue);
    expect(remote.label, 'Test transport');
  });

  test('RemoteDataSource menolak kontrak pull yang rusak', () async {
    final transport = _Transport()
      ..pullResponse = {'cursor': 4, 'changes': 'bukan-list'};
    final remote = RemoteDataSource(transport);

    expect(
      () => remote.pullChanges(4, deviceId: 'device-1'),
      throwsA(isA<RemoteDataFormatException>()),
    );
  });

  test('RemoteDataSource mencegah cursor server bergerak mundur', () async {
    final transport = _Transport()
      ..pullResponse = {'cursor': 9, 'changes': <Map<String, dynamic>>[]};
    final remote = RemoteDataSource(transport);

    expect(
      () => remote.pullChanges(10, deviceId: 'device-1'),
      throwsA(isA<RemoteDataFormatException>()),
    );
  });
}
