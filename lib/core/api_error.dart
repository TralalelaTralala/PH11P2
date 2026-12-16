import 'package:dio/dio.dart';

import 'api_kind.dart';

enum ApiErrorType {
  network,
  timeout,
  unauthorized,
  invalidKey,
  rateLimited,
  notFound,
  server,
  badResponse,
  cancelled,
  unknown,
}

/// Єдиний тип помилки для всіх API. Створюється централізовано
/// з DioException в ErrorInterceptor.
class ApiError implements Exception {
  final ApiKind api;
  final ApiErrorType type;
  final String message;
  final int? statusCode;
  final Duration? retryAfter;

  const ApiError(
    this.api,
    this.type,
    this.message, {
    this.statusCode,
    this.retryAfter,
  });

  /// Чи варто повторювати запит (RetryInterceptor).
  bool get retryable => switch (type) {
    ApiErrorType.network ||
    ApiErrorType.timeout ||
    ApiErrorType.server ||
    ApiErrorType.rateLimited => true,
    _ => false,
  };

  @override
  String toString() => '${api.provider}: $message';

  static ApiError fromDio(ApiKind api, DioException e) {
    if (e.error is ApiError) return e.error as ApiError;
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiError(
          api,
          ApiErrorType.timeout,
          'Сервер не відповідає (таймаут)',
        );
      case DioExceptionType.connectionError:
        return ApiError(
          api,
          ApiErrorType.network,
          'Немає зʼєднання з сервером',
        );
      case DioExceptionType.cancel:
        return ApiError(api, ApiErrorType.cancelled, 'Запит скасовано');
      case DioExceptionType.badCertificate:
        return ApiError(api, ApiErrorType.network, 'Недійсний сертифікат');
      case DioExceptionType.badResponse:
        final code = e.response?.statusCode ?? 0;
        final retryAfter = int.tryParse(
          e.response?.headers.value('retry-after') ?? '',
        );
        return switch (code) {
          401 when api == ApiKind.backend => ApiError(
            api,
            ApiErrorType.unauthorized,
            'Сесія завершилась, увійдіть знову',
            statusCode: code,
          ),
          401 || 403 => ApiError(
            api,
            ApiErrorType.invalidKey,
            'Невірний API-ключ ($code)',
            statusCode: code,
          ),
          404 => ApiError(
            api,
            ApiErrorType.notFound,
            'Не знайдено (404)',
            statusCode: code,
          ),
          429 => ApiError(
            api,
            ApiErrorType.rateLimited,
            'Перевищено ліміт запитів (429)',
            statusCode: code,
            retryAfter: retryAfter == null
                ? null
                : Duration(seconds: retryAfter),
          ),
          >= 500 => ApiError(
            api,
            ApiErrorType.server,
            'Помилка сервера ($code)',
            statusCode: code,
          ),
          _ => ApiError(
            api,
            ApiErrorType.badResponse,
            'Помилка запиту ($code)',
            statusCode: code,
          ),
        };
      case DioExceptionType.unknown:
        return ApiError(
          api,
          ApiErrorType.unknown,
          'Невідома помилка: ${e.error ?? e.message}',
        );
    }
  }
}
