import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_kind.dart';

/// Режим відповіді демо-сервера (для показу обробки помилок).
enum MockMode { ok, serverError, timeout, rateLimit }

/// API key management: ключі НЕ в коді.
/// Джерела: 1) введені в налаштуваннях (SharedPreferences),
///          2) --dart-define=OWM_KEY=... / NEWS_KEY / ALPHA_KEY при збірці.
/// Без ключів працює демо-режим.
class ApiKeyStore extends ChangeNotifier {
  final SharedPreferences prefs;
  ApiKeyStore(this.prefs);

  static const _defines = {
    ApiKind.weather: String.fromEnvironment('OWM_KEY'),
    ApiKind.news: String.fromEnvironment('NEWS_KEY'),
    ApiKind.stocks: String.fromEnvironment('ALPHA_KEY'),
  };

  String? key(ApiKind k) {
    final saved = prefs.getString('key.${k.name}');
    if (saved != null && saved.isNotEmpty) return saved;
    final d = _defines[k];
    return d == null || d.isEmpty ? null : d;
  }

  bool hasKey(ApiKind k) => key(k) != null;

  Future<void> setKey(ApiKind k, String value) async {
    final v = value.trim();
    if (v.isEmpty) {
      await prefs.remove('key.${k.name}');
    } else {
      await prefs.setString('key.${k.name}', v);
    }
    notifyListeners();
  }

  /// Демо-режим: відповіді дає локальний демо-сервер.
  /// За замовчуванням увімкнено, якщо немає жодного ключа.
  bool get demoMode =>
      prefs.getBool('demoMode') ??
      !(hasKey(ApiKind.weather) ||
          hasKey(ApiKind.news) ||
          hasKey(ApiKind.stocks));

  Future<void> setDemoMode(bool v) async {
    await prefs.setBool('demoMode', v);
    notifyListeners();
  }

  /// Чи йде конкретний API на справжній сервер.
  bool isReal(ApiKind k) => k != ApiKind.backend && !demoMode && hasKey(k);

  // ---- імітація збоїв для демо ----
  final Map<ApiKind, MockMode> mockModes = {
    for (final k in ApiKind.values) k: MockMode.ok,
  };

  void setMockMode(ApiKind k, MockMode m) {
    mockModes[k] = m;
    notifyListeners();
  }

  static String mask(String key) => key.length <= 6
      ? '••••'
      : '${key.substring(0, 3)}••••${key.substring(key.length - 3)}';
}
