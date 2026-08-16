import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';

String _b64(List<int> value) => base64Url.encode(value).replaceAll('=', '');

String randomToken([int bytes = 32]) {
  final random = Random.secure();
  return _b64(List<int>.generate(bytes, (_) => random.nextInt(256)));
}

String hashPassword(String password, String salt, {int rounds = 120000}) {
  final key = utf8.encode(password);
  final decodedSalt = base64Url.decode(base64Url.normalize(salt));
  var u = Hmac(sha256, key).convert([...decodedSalt, 0, 0, 0, 1]).bytes;
  final output = List<int>.from(u);
  for (var i = 1; i < rounds; i++) {
    u = Hmac(sha256, key).convert(u).bytes;
    for (var j = 0; j < output.length; j++) {
      output[j] ^= u[j];
    }
  }
  return _b64(output);
}

String legacyPasswordHash(String password, String salt, {int rounds = 120000}) {
  List<int> block = utf8.encode('$salt:$password');
  for (var i = 0; i < rounds; i++) {
    block = sha256.convert(block).bytes;
  }
  return _b64(block);
}

bool constantTimeEquals(String a, String b) {
  final aa = utf8.encode(a);
  final bb = utf8.encode(b);
  var mismatch = aa.length ^ bb.length;
  for (var i = 0; i < max(aa.length, bb.length); i++) {
    mismatch |= (i < aa.length ? aa[i] : 0) ^ (i < bb.length ? bb[i] : 0);
  }
  return mismatch == 0;
}

class TokenService {
  TokenService(this.secret);
  final String secret;

  String issue({
    required String email,
    required String role,
    int minutes = 15,
  }) {
    final header = _b64(
      utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
    );
    final now = DateTime.now().toUtc();
    final payload = _b64(
      utf8.encode(
        jsonEncode({
          'sub': email,
          'role': role,
          'iat': now.millisecondsSinceEpoch ~/ 1000,
          'exp':
              now.add(Duration(minutes: minutes)).millisecondsSinceEpoch ~/
              1000,
        }),
      ),
    );
    final signature = _b64(
      Hmac(
        sha256,
        utf8.encode(secret),
      ).convert(utf8.encode('$header.$payload')).bytes,
    );
    return '$header.$payload.$signature';
  }

  Map<String, dynamic>? verify(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final expected = _b64(
      Hmac(
        sha256,
        utf8.encode(secret),
      ).convert(utf8.encode('${parts[0]}.${parts[1]}')).bytes,
    );
    if (!constantTimeEquals(parts[2], expected)) return null;
    try {
      final payload =
          jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
              )
              as Map<String, dynamic>;
      final expiry = (payload['exp'] as num?)?.toInt() ?? 0;
      if (expiry <= DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000) {
        return null;
      }
      return payload;
    } catch (_) {
      return null;
    }
  }
}
