import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Мінімальна реалізація JWT (HS256): створення, перевірка, читання payload.
class Jwt {
  const Jwt._();

  static String _b64(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');
  static List<int> _unb64(String s) => base64Url.decode(base64Url.normalize(s));

  static String sign(Map<String, dynamic> payload, String secret) {
    final header = _b64(
      utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
    );
    final body = _b64(utf8.encode(jsonEncode(payload)));
    final sig = Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode('$header.$body'));
    return '$header.$body.${_b64(sig.bytes)}';
  }

  /// Payload без перевірки підпису (клієнт читає exp, sub).
  static Map<String, dynamic>? decode(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      return jsonDecode(utf8.decode(_unb64(parts[1]))) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Перевірка підпису і терміну дії (на «сервері»).
  static Map<String, dynamic>? verify(
    String token,
    String secret, {
    DateTime? now,
  }) {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final expected = _b64(
      Hmac(
        sha256,
        utf8.encode(secret),
      ).convert(utf8.encode('${parts[0]}.${parts[1]}')).bytes,
    );
    if (expected != parts[2]) return null;
    final p = decode(token);
    final exp = p?['exp'] as int?;
    if (p == null || exp == null) return null;
    if ((now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000 >= exp) {
      return null;
    }
    return p;
  }

  static DateTime? expiresAt(String token) {
    final exp = decode(token)?['exp'] as int?;
    return exp == null ? null : DateTime.fromMillisecondsSinceEpoch(exp * 1000);
  }
}
