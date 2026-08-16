import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import 'src/auth.dart';
import 'src/server_database.dart';

class SipBumilServer {
  SipBumilServer({
    required String databasePath,
    required String secret,
    this.allowedOrigin = '*',
  }) : database = ServerDatabase(databasePath),
       tokens = TokenService(secret);

  final ServerDatabase database;
  final TokenService tokens;
  final String allowedOrigin;
  final Map<String, Set<WebSocketChannel>> _sockets = {};

  Handler get handler {
    final router = Router()
      ..get(
        '/health',
        (_) => _json({
          'status': 'ok',
          'service': 'sip-bumil-backend',
          'time': DateTime.now().toUtc().toIso8601String(),
        }),
      )
      ..post('/api/v1/auth/login', _login)
      ..post('/api/v1/auth/register', _register)
      ..post('/api/v1/auth/refresh', _refresh)
      ..patch('/api/v1/profile/name', _updateOwnName)
      ..patch('/api/v1/profile/password', _changeOwnPassword)
      ..post('/api/v1/sync/push', _push)
      ..get('/api/v1/sync/pull', _pull)
      ..get('/api/v1/admin/audit', _audit)
      ..post('/api/v1/admin/users', _adminCreateUser)
      ..put('/api/v1/admin/users/<email>', _adminUpdateUser)
      ..delete('/api/v1/admin/users/<email>', _adminDeleteUser)
      ..get('/api/v1/ws/chat', _webSocket);
    return Pipeline()
        .addMiddleware(_cors())
        .addMiddleware(logRequests())
        .addHandler(router.call);
  }

  Future<Response> _login(Request request) async {
    final body = await _body(request);
    final user = database.authenticate(
      (body['email'] ?? '').toString().trim().toLowerCase(),
      (body['password'] ?? '').toString(),
    );
    if (user == null) {
      return _json({
        'error': 'Kredensial tidak valid atau akun terkunci.',
      }, 401);
    }
    final email = user['email'] as String;
    final role = user['role'] as String;
    final device = (body['deviceId'] ?? 'unknown').toString();
    database.audit(
      email,
      role,
      'LOGIN',
      null,
      null,
      'Autentikasi online berhasil dari perangkat $device.',
    );
    return _json({
      'accessToken': tokens.issue(email: email, role: role),
      'refreshToken': database.createRefreshSession(email, device),
      'expiresIn': 900,
      'user': {'email': email, 'name': user['name'], 'role': role},
    });
  }

  Future<Response> _register(Request request) async {
    final body = await _body(request);
    final email = (body['email'] ?? '').toString().trim().toLowerCase();
    final name = (body['name'] ?? '').toString().trim();
    final password = (body['password'] ?? '').toString();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email) ||
        name.length < 3 ||
        password.length < 8) {
      return _json({
        'error': 'Nama, email, atau kata sandi tidak memenuhi syarat.',
      }, 422);
    }
    if (!database.createUser(
      email: email,
      name: name,
      role: 'IBU_HAMIL',
      password: password,
    )) {
      return _json({'error': 'Email sudah terdaftar.'}, 409);
    }
    database.publishUserRecord(email);
    database.audit(
      email,
      'IBU_HAMIL',
      'REGISTER',
      null,
      null,
      'Pendaftaran akun ibu hamil secara online.',
    );
    return _json({'status': 'created'}, 201);
  }

  Future<Response> _refresh(Request request) async {
    final body = await _body(request);
    final user = database.consumeRefresh(
      (body['refreshToken'] ?? '').toString(),
      (body['deviceId'] ?? '').toString(),
    );
    if (user == null) {
      return _json({'error': 'Sesi penyegaran tidak valid.'}, 401);
    }
    return _json({
      'accessToken': tokens.issue(
        email: user['email'] as String,
        role: user['role'] as String,
      ),
      'expiresIn': 900,
    });
  }

  Future<Response> _updateOwnName(Request request) async {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (!{'BIDAN', 'IBU_HAMIL'}.contains(auth['role'])) {
      return _json({'error': 'Profil mandiri hanya untuk Ibu dan Bidan.'}, 403);
    }
    final body = await _body(request);
    final name = (body['name'] ?? '').toString().trim().replaceAll(
      RegExp(r'\s+'),
      ' ',
    );
    if (name.length < 2 || name.length > 120) {
      return _json({
        'error': 'Nama harus terdiri dari 2 sampai 120 karakter.',
      }, 422);
    }
    final email = auth['sub'] as String;
    if (!database.updateOwnName(email, name)) {
      return _json({'error': 'Akun tidak ditemukan atau tidak aktif.'}, 404);
    }
    database.audit(
      email,
      auth['role'] as String,
      'PROFILE_NAME_UPDATED',
      'user',
      'user:$email',
      'Pemilik akun memperbarui nama profil.',
    );
    return _json({'status': 'updated', 'name': name});
  }

  Future<Response> _changeOwnPassword(Request request) async {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (!{'BIDAN', 'IBU_HAMIL'}.contains(auth['role'])) {
      return _json({'error': 'Profil mandiri hanya untuk Ibu dan Bidan.'}, 403);
    }
    final body = await _body(request);
    final currentPassword = (body['currentPassword'] ?? '').toString();
    final newPassword = (body['newPassword'] ?? '').toString();
    if (newPassword.length < 8 || currentPassword == newPassword) {
      return _json({
        'error': 'Kata sandi baru minimal 8 karakter dan harus berbeda.',
      }, 422);
    }
    final email = auth['sub'] as String;
    if (!database.changeOwnPassword(email, currentPassword, newPassword)) {
      return _json({'error': 'Kata sandi saat ini tidak sesuai.'}, 401);
    }
    final device = (body['deviceId'] ?? 'unknown').toString();
    final role = auth['role'] as String;
    database.audit(
      email,
      role,
      'PROFILE_PASSWORD_UPDATED',
      'user',
      'user:$email',
      'Pemilik akun memperbarui kata sandi.',
    );
    return _json({
      'status': 'updated',
      'accessToken': tokens.issue(email: email, role: role),
      'refreshToken': database.createRefreshSession(email, device),
      'expiresIn': 900,
    });
  }

  Future<Response> _push(Request request) async {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    final body = await _body(request);
    return _json({
      'results': database.push(
        actorEmail: auth['sub'] as String,
        actorRole: auth['role'] as String,
        operations: body['operations'] as List? ?? const [],
      ),
    });
  }

  Response _pull(Request request) {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    final cursor =
        int.tryParse(request.url.queryParameters['cursor'] ?? '') ?? 0;
    return _json(
      database.pull(
        email: auth['sub'] as String,
        role: auth['role'] as String,
        cursor: cursor,
      ),
    );
  }

  Response _audit(Request request) {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (auth['role'] != 'ADMIN') return _json({'error': 'Khusus admin.'}, 403);
    return _json({'items': database.auditLogs()});
  }

  Future<Response> _adminCreateUser(Request request) async {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (auth['role'] != 'ADMIN') return _json({'error': 'Khusus admin.'}, 403);
    final body = await _body(request);
    final role = body['role']?.toString() ?? '';
    if (!{'ADMIN', 'BIDAN', 'IBU_HAMIL'}.contains(role) ||
        (body['password']?.toString().length ?? 0) < 8) {
      return _json({'error': 'Data akun tidak valid.'}, 422);
    }
    final ok = database.createUser(
      email: body['email'].toString(),
      name: body['name'].toString(),
      role: role,
      password: body['password'].toString(),
    );
    if (!ok) return _json({'error': 'Email sudah terdaftar.'}, 409);
    database.audit(
      auth['sub'] as String,
      'ADMIN',
      'USER_CREATED',
      'user',
      'user:${body['email']}',
      'Admin membuat akun daring.',
    );
    return _json({'status': 'created'}, 201);
  }

  Future<Response> _adminUpdateUser(Request request, String email) async {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (auth['role'] != 'ADMIN') return _json({'error': 'Khusus admin.'}, 403);
    final body = await _body(request);
    final role = body['role']?.toString() ?? '';
    if (!{'ADMIN', 'BIDAN', 'IBU_HAMIL'}.contains(role)) {
      return _json({'error': 'Peran tidak valid.'}, 422);
    }
    final rawPassword = body['password']?.toString() ?? '';
    final ok = database.updateUser(
      currentEmail: Uri.decodeComponent(email),
      email: body['email'].toString(),
      name: body['name'].toString(),
      role: role,
      password: rawPassword.isEmpty ? null : rawPassword,
    );
    if (!ok) return _json({'error': 'Akun tidak ditemukan.'}, 404);
    database.audit(
      auth['sub'] as String,
      'ADMIN',
      'USER_UPDATED',
      'user',
      'user:${body['email']}',
      'Admin memperbarui akun daring.',
    );
    return _json({'status': 'updated'});
  }

  Response _adminDeleteUser(Request request, String email) {
    final auth = _auth(request);
    if (auth == null) return _json({'error': 'Token tidak valid.'}, 401);
    if (auth['role'] != 'ADMIN') return _json({'error': 'Khusus admin.'}, 403);
    if (!database.deactivateUser(Uri.decodeComponent(email))) {
      return _json({'error': 'Akun tidak ditemukan.'}, 404);
    }
    database.audit(
      auth['sub'] as String,
      'ADMIN',
      'USER_DEACTIVATED',
      'user',
      'user:$email',
      'Admin menonaktifkan akun daring.',
    );
    return _json({'status': 'deactivated'});
  }

  FutureOr<Response> _webSocket(Request request) {
    final auth = tokens.verify(request.url.queryParameters['token'] ?? '');
    if (auth == null) {
      return _json({'error': 'Token WebSocket tidak valid.'}, 401);
    }
    final email = auth['sub'] as String;
    final role = auth['role'] as String;
    return webSocketHandler((socket, _) {
      _sockets.putIfAbsent(email, () => {}).add(socket);
      database.audit(
        email,
        role,
        'CHAT_CONNECTED',
        'message',
        null,
        'Kanal chat real-time terhubung.',
      );
      socket.stream.listen(
        (raw) {
          try {
            final event = jsonDecode(raw as String) as Map<String, dynamic>;
            if (event['type'] != 'message') return;
            final receiver = (event['receiverEmail'] ?? '')
                .toString()
                .toLowerCase();
            final body = (event['body'] ?? '').toString().trim();
            if (receiver.isEmpty ||
                body.isEmpty ||
                body.length > 4000 ||
                !database.canChat(email, receiver)) {
              return;
            }
            final envelope = jsonEncode({
              'type': 'message',
              'messageId': event['messageId'] ?? randomToken(18),
              'senderEmail': email,
              'receiverEmail': receiver,
              'body': body,
              'sentAt':
                  event['sentAt'] ?? DateTime.now().toUtc().toIso8601String(),
              'status': 'DELIVERED',
            });
            for (final target in {
              ...?_sockets[receiver],
              ...?_sockets[email],
            }) {
              target.sink.add(envelope);
            }
            database.audit(
              email,
              role,
              'CHAT_SENT',
              'message',
              event['messageId']?.toString(),
              'Pesan real-time dikirim ke $receiver.',
            );
          } catch (_) {}
        },
        onDone: () => _sockets[email]?.remove(socket),
        onError: (_) => _sockets[email]?.remove(socket),
      );
    })(request);
  }

  Map<String, dynamic>? _auth(Request request) {
    final value = request.headers[HttpHeaders.authorizationHeader] ?? '';
    return value.startsWith('Bearer ')
        ? tokens.verify(value.substring(7))
        : null;
  }

  Future<Map<String, dynamic>> _body(Request request) async {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(await request.readAsString()) as Map,
      );
    } catch (_) {
      return {};
    }
  }

  Response _json(Object body, [int status = 200]) => Response(
    status,
    body: jsonEncode(body),
    headers: {'content-type': 'application/json; charset=utf-8'},
  );

  Middleware _cors() =>
      (inner) => (request) async {
        final headers = {
          'access-control-allow-origin': allowedOrigin,
          'access-control-allow-headers': 'Origin, Content-Type, Authorization',
          'access-control-allow-methods':
              'GET, POST, PUT, PATCH, DELETE, OPTIONS',
        };
        if (request.method == 'OPTIONS') {
          return Response.ok('', headers: headers);
        }
        return (await inner(request)).change(headers: headers);
      };
  void close() => database.close();
}
