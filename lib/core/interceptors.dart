import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import 'analytics.dart';
import 'api_error.dart';
import 'api_keys.dart';
import 'api_kind.dart';
import 'rate_limiter.dart';

const kPriority = 'priority';
const kStarted = 'startedAt';
const kAttempt = 'attempt';

/// REQUEST interceptor: додає API-ключ у потрібне місце для кожного API.
class ApiKeyInterceptor extends Interceptor {
  final ApiKind api;
  final ApiKeyStore keys;
  ApiKeyInterceptor(this.api, this.keys);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final key = keys.isReal(api) ? keys.key(api)! : 'DEMO_KEY';
    switch (api) {
      case ApiKind.weather:
        options.queryParameters['appid'] = key; // OpenWeatherMap: ?appid=
      case ApiKind.news:
        options.headers['X-Api-Key'] = key; // NewsAPI: заголовок
      case ApiKind.stocks:
        options.queryParameters['apikey'] = key; // Alpha Vantage: ?apikey=
      case ApiKind.backend:
        break; // бекенд використовує JWT (AuthInterceptor)
    }
    handler.next(options);
  }
}

/// REQUEST + RESPONSE interceptor: час запиту, журнал, analytics per API.
class AnalyticsInterceptor extends Interceptor {
  final ApiKind api;
  final ApiAnalytics analytics;
  AnalyticsInterceptor(this.api, this.analytics);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[kStarted] = DateTime.now().millisecondsSinceEpoch;
    analytics.request(api);
    handler.next(options);
  }

  int _ms(RequestOptions o) =>
      DateTime.now().millisecondsSinceEpoch -
      ((o.extra[kStarted] as int?) ?? DateTime.now().millisecondsSinceEpoch);

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final o = response.requestOptions;
    analytics.response(
      api,
      RequestLog(
        DateTime.now(),
        api,
        o.method,
        o.uri.path,
        response.statusCode,
        _ms(o),
        null,
      ),
      ok: true,
    );
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final o = err.requestOptions;
    final e = ApiError.fromDio(api, err);
    analytics.response(
      api,
      RequestLog(
        DateTime.now(),
        api,
        o.method,
        o.uri.path,
        err.response?.statusCode,
        _ms(o),
        e.message,
      ),
      ok: false,
    );
    handler.next(err);
  }
}

/// REQUEST interceptor: rate limiting. Якщо ліміт вичерпано,
/// запит чекає в черзі (з урахуванням пріоритету).
class RateLimitInterceptor extends Interceptor {
  final ApiKind api;
  final RateLimiter limiter;
  final ApiAnalytics analytics;
  RateLimitInterceptor(this.api, this.limiter, this.analytics);

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final p =
        (options.extra[kPriority] as RequestPriority?) ??
        RequestPriority.normal;
    final waited = await limiter.acquire(p);
    if (waited) analytics.rateLimitWait(api);
    handler.next(options);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 429) {
      final s =
          int.tryParse(err.response?.headers.value('retry-after') ?? '') ?? 5;
      limiter.coolDown(Duration(seconds: s)); // retry after cool-down
    }
    handler.next(err);
  }
}

/// Retry with exponential backoff: 400 мс, 800 мс, 1600 мс (+ випадковий jitter).
class RetryInterceptor extends Interceptor {
  final Dio dio;
  final ApiKind api;
  final ApiAnalytics analytics;
  final int maxRetries;
  final Duration baseDelay;
  RetryInterceptor(
    this.dio,
    this.api,
    this.analytics, {
    this.maxRetries = 3,
    this.baseDelay = const Duration(milliseconds: 400),
  });

  final _rnd = Random();

  Duration delayFor(int attempt, {Duration? retryAfter}) {
    if (retryAfter != null) return retryAfter;
    final num ms = baseDelay.inMilliseconds * pow(2, attempt);
    return Duration(milliseconds: ms.toInt() + _rnd.nextInt(150));
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final o = err.requestOptions;
    final attempt = (o.extra[kAttempt] as int?) ?? 0;
    final e = ApiError.fromDio(api, err);
    if (!e.retryable || attempt >= maxRetries || o.method != 'GET') {
      return handler.next(err);
    }
    await Future<void>.delayed(delayFor(attempt, retryAfter: e.retryAfter));
    analytics.retry(api);
    o.extra[kAttempt] = attempt + 1;
    try {
      handler.resolve(await dio.fetch<dynamic>(o));
    } on DioException catch (e2) {
      handler.next(e2);
    }
  }
}

/// Централізована обробка помилок: будь-який DioException
/// перетворюється на ApiError (у полі error) з людським повідомленням.
class ErrorInterceptor extends Interceptor {
  final ApiKind api;
  ErrorInterceptor(this.api);

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    handler.next(
      err.copyWith(
        error: ApiError.fromDio(api, err),
        message: ApiError.fromDio(api, err).message,
      ),
    );
  }
}

/// Дістати ApiError з будь-якого винятку.
ApiError toApiError(ApiKind api, Object e) {
  if (e is ApiError) return e;
  if (e is DioException) return ApiError.fromDio(api, e);
  if (e is FormatException || e is TypeError) {
    return ApiError(
      api,
      ApiErrorType.badResponse,
      'Некоректна відповідь (JSON)',
    );
  }
  return ApiError(api, ApiErrorType.unknown, '$e');
}
