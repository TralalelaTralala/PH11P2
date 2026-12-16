import 'package:flutter/foundation.dart';

import '../core/api_error.dart';
import '../core/api_kind.dart';
import '../core/auth.dart';
import '../core/interceptors.dart';
import '../services/services.dart';

enum AuthStatus { loggedOut, loggingIn, loggedIn }

/// Стан авторизації (JWT).
class AuthProvider extends ChangeNotifier {
  final BackendService backend;
  final TokenStore tokens;
  AuthProvider(this.backend, this.tokens) {
    status = tokens.hasSession ? AuthStatus.loggedIn : AuthStatus.loggedOut;
  }

  late AuthStatus status;
  String? error;
  Map<String, dynamic>? profile;

  DateTime? get accessExpiresAt => tokens.accessExpiresAt;

  Future<bool> login(String username, String password) async {
    status = AuthStatus.loggingIn;
    error = null;
    notifyListeners();
    try {
      final (access, refresh) = await backend.login(username.trim(), password);
      await tokens.save(access, refresh);
      status = AuthStatus.loggedIn;
      profile = await backend.me();
      notifyListeners();
      return true;
    } catch (e) {
      final err = toApiError(ApiKind.backend, e);
      error = err.statusCode == 401 || err.type == ApiErrorType.unauthorized
          ? 'Невірний логін або пароль'
          : err.message;
      status = AuthStatus.loggedOut;
      notifyListeners();
      return false;
    }
  }

  Future<void> loadProfile() async {
    try {
      profile = await backend.me();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> logout() async {
    await tokens.clear();
    profile = null;
    status = AuthStatus.loggedOut;
    notifyListeners();
  }

  /// Викликається AuthInterceptor, якщо refresh не вдався.
  void sessionExpired() {
    status = AuthStatus.loggedOut;
    error = 'Сесія завершилась, увійдіть знову';
    notifyListeners();
  }
}
