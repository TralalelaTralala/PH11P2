import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Кеш останніх успішних відповідей (для fallback при помилці).
class CacheStore {
  final SharedPreferences prefs;
  CacheStore(this.prefs);

  static const _prefix = 'cache.';

  Future<void> put(String key, Object? json) => prefs.setString(
    '$_prefix$key',
    jsonEncode({'savedAt': DateTime.now().toIso8601String(), 'data': json}),
  );

  /// Повертає (дані, час збереження) або null.
  (Object?, DateTime)? get(String key) {
    final raw = prefs.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return (m['data'], DateTime.parse(m['savedAt'] as String));
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    for (final k
        in prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await prefs.remove(k);
    }
  }
}
