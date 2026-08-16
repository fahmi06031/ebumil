import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:sip_bumil_backend/server.dart';

Future<void> main() async {
  final host = Platform.environment['SIP_BACKEND_HOST'] ?? '127.0.0.1';
  final port =
      int.tryParse(Platform.environment['SIP_BACKEND_PORT'] ?? '') ?? 8088;
  final path =
      Platform.environment['SIP_BACKEND_DB'] ?? 'data/sip_bumil_server.sqlite';
  final configuredSecret = Platform.environment['SIP_BACKEND_SECRET'];
  final origin = Platform.environment['SIP_CORS_ORIGIN'] ?? '*';
  File(path).parent.createSync(recursive: true);
  if (host != '127.0.0.1' && (configuredSecret == null || origin == '*')) {
    stderr.writeln(
      'SIP_BACKEND_SECRET dan SIP_CORS_ORIGIN spesifik wajib diatur sebelum server dibuka ke jaringan.',
    );
    exitCode = 78;
    return;
  }
  final secret = configuredSecret ?? _ephemeralSecret();
  final app = SipBumilServer(
    databasePath: path,
    secret: secret,
    allowedOrigin: origin,
  );
  final server = await shelf_io.serve(app.handler, host, port);
  stdout.writeln(
    'SIP BUMIL backend aktif di http://${server.address.host}:${server.port}',
  );
}

String _ephemeralSecret() {
  final random = Random.secure();
  return base64Url.encode(List<int>.generate(48, (_) => random.nextInt(256)));
}
