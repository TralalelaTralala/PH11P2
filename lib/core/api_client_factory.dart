import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../mock/demo_servers.dart';
import '../mock/mock_server.dart';
import 'analytics.dart';
import 'api_keys.dart';
import 'api_kind.dart';
import 'auth.dart';
import 'interceptors.dart';
import 'rate_limiter.dart';

/// Адаптер: справжня мережа або демо-сервер (залежно від налаштувань).
class SwitchingAdapter implements HttpClientAdapter {
  final ApiKind api;
  final ApiKeyStore keys;
  final HttpClientAdapter real;
  final MockServer demo;
  SwitchingAdapter(this.api, this.keys, this.real, this.demo);

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) => keys.isReal(api)
      ? real.fetch(o, body, cancel)
      : demo.fetch(o, body, cancel);

  @override
  void close({bool force = false}) => real.close(force: force);
}

/// Залежності для створення клієнтів.
class ApiEnvironment {
  final ApiKeyStore keys;
  final ApiAnalytics analytics;
  final TokenStore tokens;
  late final Map<ApiKind, RateLimiter> limiters;
  void Function() onSessionExpired = () {};

  /// Ліміти безкоштовних тарифів (у демо - коротше вікно, щоб було видно чергу).
  static const defaultLimits = <ApiKind, (int, Duration)>{
    ApiKind.weather: (60, Duration(minutes: 1)),
    ApiKind.news: (20, Duration(seconds: 30)),
    ApiKind.stocks: (5, Duration(seconds: 12)),
    ApiKind.backend: (30, Duration(seconds: 10)),
  };

  ApiEnvironment({
    required this.keys,
    required this.tokens,
    ApiAnalytics? analytics,
    Map<ApiKind, (int, Duration)> limits = defaultLimits,
  }) : analytics = analytics ?? ApiAnalytics.instance {
    limiters = {
      for (final e in limits.entries)
        e.key: RateLimiter(
          maxRequests: e.value.$1,
          window: e.value.$2,
          onQueueChanged: (n) => this.analytics.queueSize(e.key, n),
        ),
    };
  }
}

/// Alpha Vantage при перевищенні ліміту повертає 200 з полем "Note"
/// або "Information". Перетворюємо це на 429, щоб спрацювали
/// cool-down у RateLimiter і повтор у RetryInterceptor.
class AlphaVantageLimitInterceptor extends Interceptor {
  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final d = response.data;
    if (d is Map && (d.containsKey('Note') || d.containsKey('Information'))) {
      return handler.reject(
        DioException(
          requestOptions: response.requestOptions,
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: response.requestOptions,
            statusCode: 429,
            data: d,
            headers: Headers.fromMap({
              'retry-after': ['6'],
            }),
          ),
        ),
        true,
      );
    }
    handler.next(response);
  }
}

/// Multiple Dio instances: окремий клієнт для кожного API
/// зі своїм base URL, заголовками, таймаутами і обробкою помилок.
class ApiClientFactory {
  const ApiClientFactory._();

  static Dio _build(
    ApiEnvironment env,
    ApiKind api, {
    required String baseUrl,
    required MockServer demo,
    Map<String, String> headers = const {},
    Duration timeout = const Duration(seconds: 10),
    List<Interceptor> first = const [],
  }) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: timeout,
        receiveTimeout: timeout,
        headers: {'Accept': 'application/json', ...headers},
      ),
    );
    dio.httpClientAdapter = SwitchingAdapter(
      api,
      env.keys,
      Dio().httpClientAdapter,
      demo,
    );
    dio.interceptors.addAll([
      ...first,
      ApiKeyInterceptor(api, env.keys), // request: ключ
      RateLimitInterceptor(
        api,
        env.limiters[api]!,
        env.analytics,
      ), // request: черга
      AnalyticsInterceptor(
        api,
        env.analytics,
      ), // request + response: час, журнал
      RetryInterceptor(dio, api, env.analytics), // error: exponential backoff
      ErrorInterceptor(api), // error: DioException -> ApiError
    ]);
    return dio;
  }

  static Dio createWeatherClient(ApiEnvironment env) => _build(
    env,
    ApiKind.weather,
    baseUrl: 'https://api.openweathermap.org/data/2.5',
    demo: WeatherDemoServer(env.keys),
  );

  static Dio createNewsClient(ApiEnvironment env) => _build(
    env,
    ApiKind.news,
    baseUrl: 'https://newsapi.org/v2',
    headers: {'User-Agent': 'MultiApiAggregator/1.0'},
    demo: NewsDemoServer(env.keys),
  );

  static Dio createStocksClient(ApiEnvironment env) => _build(
    env,
    ApiKind.stocks,
    baseUrl: 'https://www.alphavantage.co',
    timeout: const Duration(seconds: 15),
    demo: StocksDemoServer(env.keys),
    first: [AlphaVantageLimitInterceptor()],
  );

  /// Бекенд застосунку з JWT-авторизацією.
  static Dio createBackendClient(
    ApiEnvironment env, {
    BackendDemoServer? server,
  }) {
    final demo = server ?? BackendDemoServer(env.keys);
    final dio = _build(
      env,
      ApiKind.backend,
      baseUrl: 'https://aggregator.demo/api',
      demo: demo,
    );
    final refreshDio = Dio(BaseOptions(baseUrl: 'https://aggregator.demo/api'))
      ..httpClientAdapter = demo;
    dio.interceptors.insert(
      0,
      AuthInterceptor(
        dio: dio,
        refreshDio: refreshDio,
        tokens: env.tokens,
        analytics: env.analytics,
        onSessionExpired: () => env.onSessionExpired(),
      ),
    );
    return dio;
  }
}
