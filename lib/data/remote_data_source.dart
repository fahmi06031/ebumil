import '../services/sync_transport.dart';

/// Sumber data jarak jauh untuk protokol sinkronisasi.
///
/// Implementasi transport dapat berupa Supabase Edge Function atau backend
/// lokal untuk pengujian. Data source ini menjaga kontrak respons jaringan
/// sebelum data diteruskan ke cache Drift.
class RemoteDataSource {
  const RemoteDataSource(this.transport);

  final SyncTransport transport;

  String get label => transport.label;
  bool get authenticated => transport.authenticated;

  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) =>
      transport.health(timeout: timeout);

  Future<Map<String, dynamic>> pushOperations(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async {
    final response = await transport.push(operations, deviceId: deviceId);
    final results = response['results'];
    if (results is! List) {
      throw const RemoteDataFormatException(
        'Respons push tidak memiliki daftar results.',
      );
    }
    for (final result in results) {
      if (result is! Map || result['status'] is! String) {
        throw const RemoteDataFormatException(
          'Salah satu hasil push tidak valid.',
        );
      }
    }
    return response;
  }

  Future<Map<String, dynamic>> pullChanges(
    int cursor, {
    required String deviceId,
  }) async {
    final response = await transport.pull(cursor, deviceId: deviceId);
    final nextCursor = response['cursor'];
    final changes = response['changes'];
    if (nextCursor is! num || changes is! List) {
      throw const RemoteDataFormatException(
        'Respons pull tidak memiliki cursor atau daftar changes yang valid.',
      );
    }
    if (nextCursor.toInt() < cursor) {
      throw const RemoteDataFormatException(
        'Cursor server tidak boleh mundur.',
      );
    }
    for (final change in changes) {
      if (change is! Map) {
        throw const RemoteDataFormatException(
          'Salah satu perubahan server tidak valid.',
        );
      }
    }
    return response;
  }
}

class RemoteDataFormatException implements FormatException {
  const RemoteDataFormatException(this.message, [this.source, this.offset]);

  @override
  final String message;
  @override
  final dynamic source;
  @override
  final int? offset;

  @override
  String toString() => message;
}
