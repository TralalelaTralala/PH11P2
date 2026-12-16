import 'dart:async';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analytics.dart';
import 'jwt.dart';

/// Сховище токенів (access + refresh).
class TokenStore {
  final SharedPreferences prefs;
  TokenStore(this.prefs);

  String? get access => prefs.getString('jwt.access');
  String? get refresh => prefs.getString('jwt.refresh');
  bool get hasSession => refresh != null;

  DateTime? get accessExpiresAt =>
      access == null ? null : Jwt.expiresAt(access!);

  Future<void> save(String access, String refresh) async {
    await prefs.setString('jwt.access', access);
    await prefs.setString('jwt.refresh', refresh);
  }

  Future<void> clear() async {
    await prefs.remove('jwt.access');
    await prefs.remove('jwt.refresh');
  }
}

/// JWT-авторизація для бекенду:
///  - додає `Authorization: Bearer <access>`;
///  - якщо access майже прострочений - оновлює заздалегідь;
///  - на 401 оновлює токен через /auth/refresh і повторює запит.
/// QueuedInterceptor гарантує, що паралельні запити не оновлюють токен двічі.
class AuthInterceptor extends QueuedInterceptor {
  final Dio dio;
  final Dio refreshDio; // окремий клієнт без цього інтерсептора
  final TokenStore tokens;
  final ApiAnalytics analytics;
  final void Function() onSessionExpired;

  AuthInterceptor({
    required this.dio,
    required this.refreshDio,
    required this.tokens,
    required this.analytics,
    required this.onSessionExpired,
  });

  bool _isAuthPath(RequestOptions o) => o.path.contains('/auth/');

  Future<bool> _refresh() async {
    final rt = tokens.refresh;
    if (rt == null) return false;
    try {
      final r = await refreshDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': rt},
      );
      await tokens.save(
        r.data!['accessToken'] as String,
        r.data!['refreshToken'] as String,
      );
      analytics.tokenRefresh();
      return true;
    } catch (_) {
      await tokens.clear();
      onSessionExpired();
      return false;
    }
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isAuthPath(options)) {
      final exp = tokens.accessExpiresAt;
      // Проактивне оновлення за 5 секунд до закінчення.
      if (exp != null &&
          DateTime.now().isAfter(exp.subtract(const Duration(seconds: 5)))) {
        await _refresh();
      }
      final at = tokens.access;
      if (at != null) options.headers['Authorization'] = 'Bearer $at';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final o = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _isAuthPath(o) ||
        o.extra['authRetried'] == true) {
      return handler.next(err);
    }
    if (!await _refresh()) return handler.next(err);
    o.extra['authRetried'] = true;
    o.headers['Authorization'] = 'Bearer ${tokens.access}';
    try {
      handler.resolve(await dio.fetch<dynamic>(o));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
