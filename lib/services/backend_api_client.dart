import 'dart:convert';
import 'package:http/http.dart' as http;
import 'sync_transport.dart';

class BackendSession {
  const BackendSession({
    required this.accessToken,
    required this.refreshToken,
    required this.email,
    required this.name,
    required this.role,
  });
  final String accessToken;
  final String refreshToken;
  final String email;
  final String name;
  final String role;
}

class BackendApiClient implements SyncTransport {
  BackendApiClient({String? baseUrl, http.Client? client})
    : baseUri = Uri.parse(
        baseUrl ??
            const String.fromEnvironment(
              'SIP_BACKEND_URL',
              defaultValue: 'http://127.0.0.1:8088',
            ),
      ),
      _client = client ?? http.Client();

  final Uri baseUri;
  final http.Client _client;
  String? accessToken;
  String? refreshToken;
  String? _deviceId;

  @override
  String get label => baseUri.toString();

  @override
  bool get authenticated => accessToken != null;

  Uri _uri(String path, [Map<String, dynamic>? query]) => baseUri
      .resolve(path)
      .replace(
        queryParameters: query?.map((key, value) => MapEntry(key, '$value')),
      );

  @override
  Future<bool> health({Duration timeout = const Duration(seconds: 3)}) async {
    try {
      final response = await _client.get(_uri('/health')).timeout(timeout);
      return response.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<BackendSession> login({
    required String email,
    required String password,
    required String deviceId,
  }) async {
    _deviceId = deviceId;
    final response = await _client
        .post(
          _uri('/api/v1/auth/login'),
          headers: _jsonHeaders,
          body: jsonEncode({
            'email': email,
            'password': password,
            'deviceId': deviceId,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decode(response);
    if (response.statusCode != 200)
      throw BackendException(
        data['error']?.toString() ?? 'Autentikasi online gagal.',
        response.statusCode,
      );
    accessToken = data['accessToken'] as String;
    refreshToken = data['refreshToken'] as String;
    final user = Map<String, dynamic>.from(data['user'] as Map);
    return BackendSession(
      accessToken: accessToken!,
      refreshToken: refreshToken!,
      email: user['email'] as String,
      name: user['name'] as String,
      role: user['role'] as String,
    );
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await _client
        .post(
          _uri('/api/v1/auth/register'),
          headers: _jsonHeaders,
          body: jsonEncode({
            'name': name,
            'email': email,
            'password': password,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final data = _decode(response);
    if (response.statusCode != 201)
      throw BackendException(
        data['error']?.toString() ?? 'Pendaftaran online gagal.',
        response.statusCode,
      );
  }

  @override
  Future<Map<String, dynamic>> push(
    List<Map<String, dynamic>> operations, {
    required String deviceId,
  }) async {
    _deviceId = deviceId;
    var response = await _client
        .post(
          _uri('/api/v1/sync/push'),
          headers: _authHeaders,
          body: jsonEncode({'operations': operations}),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 && await _refreshAccess())
      response = await _client
          .post(
            _uri('/api/v1/sync/push'),
            headers: _authHeaders,
            body: jsonEncode({'operations': operations}),
          )
          .timeout(const Duration(seconds: 15));
    final data = _decode(response);
    if (response.statusCode != 200)
      throw BackendException(
        data['error']?.toString() ?? 'Push gagal.',
        response.statusCode,
      );
    return data;
  }

  @override
  Future<Map<String, dynamic>> pull(
    int cursor, {
    required String deviceId,
  }) async {
    _deviceId = deviceId;
    var response = await _client
        .get(
          _uri('/api/v1/sync/pull', {'cursor': cursor}),
          headers: _authHeaders,
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 401 && await _refreshAccess())
      response = await _client
          .get(
            _uri('/api/v1/sync/pull', {'cursor': cursor}),
            headers: _authHeaders,
          )
          .timeout(const Duration(seconds: 15));
    final data = _decode(response);
    if (response.statusCode != 200)
      throw BackendException(
        data['error']?.toString() ?? 'Pull gagal.',
        response.statusCode,
      );
    return data;
  }

  Future<void> adminCreateUser({
    required String name,
    required String email,
    required String password,
    required String role,
  }) => _adminUserRequest('POST', '/api/v1/admin/users', {
    'name': name,
    'email': email,
    'password': password,
    'role': role,
  }, 201);
  Future<void> adminUpdateUser({
    required String currentEmail,
    required String name,
    required String email,
    String? password,
    required String role,
  }) => _adminUserRequest(
    'PUT',
    '/api/v1/admin/users/${Uri.encodeComponent(currentEmail)}',
    {'name': name, 'email': email, 'password': password ?? '', 'role': role},
    200,
  );
  Future<void> adminDeleteUser(String email) => _adminUserRequest(
    'DELETE',
    '/api/v1/admin/users/${Uri.encodeComponent(email)}',
    null,
    200,
  );

  Future<void> updateOwnName(String name) async {
    final data = await _profileRequest('/api/v1/profile/name', {'name': name});
    if (data['status'] != 'updated') {
      throw const BackendException('Nama profil gagal diperbarui.', 500);
    }
  }

  Future<void> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await _profileRequest('/api/v1/profile/password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
      'deviceId': _deviceId ?? 'unknown',
    });
    accessToken = data['accessToken'] as String;
    refreshToken = data['refreshToken'] as String;
  }

  Future<Map<String, dynamic>> _profileRequest(
    String path,
    Map<String, dynamic> body,
  ) async {
    Future<http.Response> send() async {
      final request = http.Request('PATCH', _uri(path))
        ..headers.addAll(_authHeaders)
        ..body = jsonEncode(body);
      return http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 10)),
      );
    }

    var response = await send();
    var data = _decode(response);
    if (response.statusCode == 401 &&
        data['error'] == 'Token tidak valid.' &&
        await _refreshAccess()) {
      response = await send();
      data = _decode(response);
    }
    if (response.statusCode != 200) {
      throw BackendException(
        data['error']?.toString() ?? 'Perubahan profil online gagal.',
        response.statusCode,
      );
    }
    return data;
  }

  Future<void> _adminUserRequest(
    String method,
    String path,
    Map<String, dynamic>? body,
    int expected,
  ) async {
    Future<http.Response> send() async {
      final request = http.Request(method, _uri(path))
        ..headers.addAll(_authHeaders);
      if (body != null) request.body = jsonEncode(body);
      return http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 10)),
      );
    }

    var response = await send();
    if (response.statusCode == 401 && await _refreshAccess())
      response = await send();
    final data = _decode(response);
    if (response.statusCode != expected)
      throw BackendException(
        data['error']?.toString() ?? 'Operasi pengguna online gagal.',
        response.statusCode,
      );
  }

  Future<bool> _refreshAccess() async {
    if (refreshToken == null || _deviceId == null) return false;
    try {
      final response = await _client
          .post(
            _uri('/api/v1/auth/refresh'),
            headers: _jsonHeaders,
            body: jsonEncode({
              'refreshToken': refreshToken,
              'deviceId': _deviceId,
            }),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return false;
      accessToken = _decode(response)['accessToken'] as String;
      return true;
    } catch (_) {
      return false;
    }
  }

  Uri chatUri() {
    final scheme = baseUri.scheme == 'https' ? 'wss' : 'ws';
    return baseUri.replace(
      scheme: scheme,
      path: '/api/v1/ws/chat',
      queryParameters: {'token': accessToken ?? ''},
    );
  }

  Map<String, String> get _jsonHeaders => const {
    'content-type': 'application/json',
  };
  Map<String, String> get _authHeaders => {
    'content-type': 'application/json',
    'authorization': 'Bearer ${accessToken ?? ''}',
  };
  Map<String, dynamic> _decode(http.Response response) {
    try {
      return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (_) {
      return {'error': 'Respons server tidak valid.'};
    }
  }

  void clearSession() {
    accessToken = null;
    refreshToken = null;
    _deviceId = null;
  }

  void close() => _client.close();
}

class BackendException implements Exception {
  const BackendException(this.message, this.statusCode);
  final String message;
  final int statusCode;
  @override
  String toString() => message;
}
