import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sip_bumil_backend/server.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

void main() {
  late SipBumilServer server;
  setUp(
    () => server = SipBumilServer(
      databasePath: ':memory:',
      secret: 'test-secret-with-enough-randomness',
    ),
  );
  tearDown(() => server.close());

  Future<Response> send(
    String method,
    String path, {
    Object? body,
    String? token,
  }) async => await server.handler(
    Request(
      method,
      Uri.parse('http://localhost$path'),
      headers: {
        'content-type': 'application/json',
        if (token != null) 'authorization': 'Bearer $token',
      },
      body: body == null ? null : jsonEncode(body),
    ),
  );

  test(
    'login online menghasilkan token akses yang dapat diverifikasi',
    () async {
      final response = await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'ibu@sipbumil.id',
          'password': 'demo123',
          'deviceId': 'device-a',
        },
      );
      expect(response.statusCode, 200);
      final data = jsonDecode(await response.readAsString());
      expect(data['user']['role'], 'IBU_HAMIL');
      expect(
        server.tokens.verify(data['accessToken'])?['sub'],
        'ibu@sipbumil.id',
      );
    },
  );

  test('registrasi online menolak duplikasi dan kata sandi lemah', () async {
    expect(
      (await send(
        'POST',
        '/api/v1/auth/register',
        body: {
          'name': 'Ibu Baru',
          'email': 'baru@sipbumil.id',
          'password': 'rahasia123',
          'role': 'ADMIN',
        },
      )).statusCode,
      201,
    );
    final registeredLogin = jsonDecode(
      await (await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'baru@sipbumil.id',
          'password': 'rahasia123',
          'deviceId': 'registered-device',
        },
      )).readAsString(),
    );
    expect(registeredLogin['user']['role'], 'IBU_HAMIL');
    expect(
      (await send(
        'POST',
        '/api/v1/auth/register',
        body: {
          'name': 'Ibu Baru',
          'email': 'baru@sipbumil.id',
          'password': 'rahasia123',
        },
      )).statusCode,
      409,
    );
    expect(
      (await send(
        'POST',
        '/api/v1/auth/register',
        body: {'name': 'Ibu', 'email': 'x@sipbumil.id', 'password': '123'},
      )).statusCode,
      422,
    );
  });

  test('ibu dan bidan dapat mengubah nama dan kata sandi sendiri', () async {
    for (final account in [
      ('ibu@sipbumil.id', 'Nama Ibu Baru'),
      ('bidan@sipbumil.id', 'Nama Bidan Baru'),
    ]) {
      final login = jsonDecode(
        await (await send(
          'POST',
          '/api/v1/auth/login',
          body: {
            'email': account.$1,
            'password': 'demo123',
            'deviceId': 'profile-test',
          },
        )).readAsString(),
      );
      final token = login['accessToken'] as String;
      final nameResponse = await send(
        'PATCH',
        '/api/v1/profile/name',
        token: token,
        body: {'name': account.$2},
      );
      expect(nameResponse.statusCode, 200);

      final wrongPassword = await send(
        'PATCH',
        '/api/v1/profile/password',
        token: token,
        body: {
          'currentPassword': 'salah',
          'newPassword': 'password-baru',
          'deviceId': 'profile-test',
        },
      );
      expect(wrongPassword.statusCode, 401);

      final passwordResponse = await send(
        'PATCH',
        '/api/v1/profile/password',
        token: token,
        body: {
          'currentPassword': 'demo123',
          'newPassword': 'password-baru',
          'deviceId': 'profile-test',
        },
      );
      expect(passwordResponse.statusCode, 200);
      final passwordData = jsonDecode(await passwordResponse.readAsString());
      expect(passwordData['accessToken'], isNotEmpty);
      expect(passwordData['refreshToken'], isNotEmpty);

      expect(
        (await send(
          'POST',
          '/api/v1/auth/login',
          body: {
            'email': account.$1,
            'password': 'demo123',
            'deviceId': 'old-password',
          },
        )).statusCode,
        401,
      );
      final relogin = await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': account.$1,
          'password': 'password-baru',
          'deviceId': 'new-password',
        },
      );
      expect(relogin.statusCode, 200);
      expect(
        (jsonDecode(await relogin.readAsString())['user'] as Map)['name'],
        account.$2,
      );
    }
  });

  test('admin ditolak memakai endpoint profil mandiri', () async {
    final login = jsonDecode(
      await (await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'admin@sipbumil.id',
          'password': 'demo123',
          'deviceId': 'admin-profile-test',
        },
      )).readAsString(),
    );
    expect(
      (await send(
        'PATCH',
        '/api/v1/profile/name',
        token: login['accessToken'] as String,
        body: {'name': 'Admin Baru'},
      )).statusCode,
      403,
    );
  });

  test(
    'push-pull menyebarkan data dan mencegah perubahan artikel oleh ibu',
    () async {
      final login = jsonDecode(
        await (await send(
          'POST',
          '/api/v1/auth/login',
          body: {
            'email': 'ibu@sipbumil.id',
            'password': 'demo123',
            'deviceId': 'a',
          },
        )).readAsString(),
      );
      final token = login['accessToken'] as String;
      final pushed = jsonDecode(
        await (await send(
          'POST',
          '/api/v1/sync/push',
          token: token,
          body: {
            'operations': [
              {
                'operationId': 'op-1',
                'entityType': 'message',
                'entityKey': 'message:one',
                'operation': 'UPSERT',
                'ownerEmail': 'ibu@sipbumil.id',
                'baseVersion': 0,
                'payload': {
                  'body': 'Halo',
                  'senderEmail': 'ibu@sipbumil.id',
                  'receiverEmail': 'bidan@sipbumil.id',
                },
              },
              {
                'operationId': 'op-2',
                'entityType': 'article',
                'entityKey': 'article:bad',
                'operation': 'UPSERT',
                'baseVersion': 0,
                'payload': {'title': 'Tidak boleh'},
              },
            ],
          },
        )).readAsString(),
      );
      expect(pushed['results'][0]['status'], 'APPLIED');
      expect(pushed['results'][1]['status'], 'FORBIDDEN');
      final repeated = jsonDecode(
        await (await send(
          'POST',
          '/api/v1/sync/push',
          token: token,
          body: {
            'operations': [
              {
                'operationId': 'op-1',
                'entityType': 'message',
                'entityKey': 'message:one',
                'operation': 'UPSERT',
                'ownerEmail': 'ibu@sipbumil.id',
                'baseVersion': 0,
                'payload': {
                  'body': 'Halo',
                  'senderEmail': 'ibu@sipbumil.id',
                  'receiverEmail': 'bidan@sipbumil.id',
                },
              },
            ],
          },
        )).readAsString(),
      );
      expect(repeated['results'][0]['status'], 'APPLIED');
      expect(repeated['results'][0]['serverVersion'], 1);
      final pulled = jsonDecode(
        await (await send(
          'GET',
          '/api/v1/sync/pull?cursor=0',
          token: token,
        )).readAsString(),
      );
      expect(pulled['changes'], hasLength(1));
      expect(pulled['changes'][0]['payload']['body'], 'Halo');
    },
  );

  test('audit server hanya dapat dibaca admin', () async {
    Future<String> login(String email) async => jsonDecode(
      await (await send(
        'POST',
        '/api/v1/auth/login',
        body: {'email': email, 'password': 'demo123', 'deviceId': 'audit'},
      )).readAsString(),
    )['accessToken'];
    expect(
      (await send(
        'GET',
        '/api/v1/admin/audit',
        token: await login('ibu@sipbumil.id'),
      )).statusCode,
      403,
    );
    final response = await send(
      'GET',
      '/api/v1/admin/audit',
      token: await login('admin@sipbumil.id'),
    );
    expect(response.statusCode, 200);
    expect(
      (jsonDecode(await response.readAsString())['items'] as List),
      isNotEmpty,
    );
  });

  test(
    'admin membuat akun online yang dapat login dari perangkat lain',
    () async {
      final adminLogin = jsonDecode(
        await (await send(
          'POST',
          '/api/v1/auth/login',
          body: {
            'email': 'admin@sipbumil.id',
            'password': 'demo123',
            'deviceId': 'admin-device',
          },
        )).readAsString(),
      );
      final created = await send(
        'POST',
        '/api/v1/admin/users',
        token: adminLogin['accessToken'],
        body: {
          'name': 'Bidan Perangkat Baru',
          'email': 'bidan.baru@sipbumil.id',
          'password': 'rahasia123',
          'role': 'BIDAN',
        },
      );
      expect(created.statusCode, 201);
      final login = await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'bidan.baru@sipbumil.id',
          'password': 'rahasia123',
          'deviceId': 'new-device',
        },
      );
      expect(login.statusCode, 200);
    },
  );

  test('seluruh CRUD akun backend tercatat di audit admin', () async {
    final adminLogin = jsonDecode(
      await (await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'admin@sipbumil.id',
          'password': 'demo123',
          'deviceId': 'admin-audit-device',
        },
      )).readAsString(),
    );
    final token = adminLogin['accessToken'] as String;
    const email = 'audit.crud@sipbumil.id';
    expect(
      (await send(
        'POST',
        '/api/v1/admin/users',
        token: token,
        body: {
          'name': 'Akun Audit CRUD',
          'email': email,
          'password': 'rahasia123',
          'role': 'BIDAN',
        },
      )).statusCode,
      201,
    );
    expect(
      (await send(
        'PUT',
        '/api/v1/admin/users/${Uri.encodeComponent(email)}',
        token: token,
        body: {
          'name': 'Akun Audit Diperbarui',
          'email': email,
          'role': 'BIDAN',
        },
      )).statusCode,
      200,
    );
    expect(
      (await send(
        'DELETE',
        '/api/v1/admin/users/${Uri.encodeComponent(email)}',
        token: token,
      )).statusCode,
      200,
    );

    final response = await send('GET', '/api/v1/admin/audit', token: token);
    final items = (jsonDecode(await response.readAsString())['items'] as List)
        .cast<Map<String, dynamic>>();
    expect(
      items.map((item) => item['action']),
      containsAll(['USER_CREATED', 'USER_UPDATED', 'USER_DEACTIVATED']),
    );
    expect(
      items
          .where((item) => item['actor_role'] == 'ADMIN')
          .every((item) => !item['detail'].toString().contains('rahasia123')),
      isTrue,
    );
  });

  test('non-admin ditolak membuat akun melalui endpoint admin', () async {
    final motherLogin = jsonDecode(
      await (await send(
        'POST',
        '/api/v1/auth/login',
        body: {
          'email': 'ibu@sipbumil.id',
          'password': 'demo123',
          'deviceId': 'mother-device',
        },
      )).readAsString(),
    );

    final response = await send(
      'POST',
      '/api/v1/admin/users',
      token: motherLogin['accessToken'],
      body: {
        'name': 'Admin Tidak Sah',
        'email': 'admin.tidak.sah@sipbumil.id',
        'password': 'rahasia123',
        'role': 'ADMIN',
      },
    );

    expect(response.statusCode, 403);
  });

  test('dua perangkat menerima chat melalui WebSocket secara real-time', () async {
    final httpServer = await shelf_io.serve(
      server.handler,
      InternetAddress.loopbackIPv4,
      0,
    );
    addTearDown(httpServer.close);
    final ibu = WebSocketChannel.connect(
      Uri.parse(
        'ws://127.0.0.1:${httpServer.port}/api/v1/ws/chat?token=${server.tokens.issue(email: 'ibu@sipbumil.id', role: 'IBU_HAMIL')}',
      ),
    );
    final bidan = WebSocketChannel.connect(
      Uri.parse(
        'ws://127.0.0.1:${httpServer.port}/api/v1/ws/chat?token=${server.tokens.issue(email: 'bidan@sipbumil.id', role: 'BIDAN')}',
      ),
    );
    addTearDown(ibu.sink.close);
    addTearDown(bidan.sink.close);
    await Future.wait([ibu.ready, bidan.ready]);
    final received = bidan.stream.first.timeout(const Duration(seconds: 3));
    ibu.sink.add(
      jsonEncode({
        'type': 'message',
        'messageId': 'message:realtime-test',
        'receiverEmail': 'bidan@sipbumil.id',
        'body': 'Pesan lintas perangkat',
      }),
    );
    final event = jsonDecode(await received as String);
    expect(event['body'], 'Pesan lintas perangkat');
    expect(event['senderEmail'], 'ibu@sipbumil.id');
  });
}
