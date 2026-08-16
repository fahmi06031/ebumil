import 'package:supabase_flutter/supabase_flutter.dart';

import 'sync_transport.dart';

class SupabaseSyncTransport implements SyncTransport {
  SupabaseSyncTransport(this.client);

  final SupabaseClient client;

  @override
  String get label => 'Supabase Edge Function / PostgreSQL';

  @override
  bool get authenticated => client.auth.currentSession != null;

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async {
    if (!authenticated) return false;
    try {
      final response = await client.functions
          .invoke(
            'sync',
            body: const {'action': 'health'},
            headers: _authorizationHeaders,
          )
          .timeout(timeout);
      return response.status >= 200 && response.status < 300;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) => _invoke({
    'action': 'push',
    'deviceIdentifier': deviceId,
    'operations': operations,
  });

  @override
  Future<Map<String, dynamic>> pull(int cursor, {required String deviceId}) =>
      _invoke({
        'action': 'pull',
        'deviceIdentifier': deviceId,
        'cursor': cursor,
      });

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    if (!authenticated) {
      throw StateError('Sesi Supabase tidak tersedia untuk sinkronisasi.');
    }
    final response = await client.functions.invoke(
      'sync',
      body: body,
      headers: _authorizationHeaders,
    );
    final data = response.data;
    if (response.status < 200 || response.status >= 300) {
      final message = data is Map
          ? data['error']?.toString()
          : 'Edge Function sync mengembalikan HTTP ${response.status}.';
      throw StateError(message ?? 'Sinkronisasi Supabase gagal.');
    }
    if (data is! Map) {
      throw const FormatException('Respons Edge Function sync tidak valid.');
    }
    return Map<String, dynamic>.from(data);
  }

  Map<String, String> get _authorizationHeaders => {
    'Authorization': 'Bearer ${client.auth.currentSession?.accessToken ?? ''}',
  };
}
