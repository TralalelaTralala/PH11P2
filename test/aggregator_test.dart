import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multi_api/core/analytics.dart';
import 'package:multi_api/core/api_client_factory.dart';
import 'package:multi_api/core/api_error.dart';
import 'package:multi_api/core/api_keys.dart';
import 'package:multi_api/core/api_kind.dart';
import 'package:multi_api/core/auth.dart';
import 'package:multi_api/core/cache_store.dart';
import 'package:multi_api/core/jwt.dart';
import 'package:multi_api/core/rate_limiter.dart';
import 'package:multi_api/mock/demo_servers.dart';
import 'package:multi_api/services/services.dart';
import 'package:multi_api/state/aggregator_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(ApiEnvironment, SharedPreferences)> env({
  Map<ApiKind, (int, Duration)>? limits,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final analytics = ApiAnalytics.instance..reset();
  return (
    ApiEnvironment(
      keys: ApiKeyStore(prefs),
      tokens: TokenStore(prefs),
      analytics: analytics,
      limits: limits ?? ApiEnvironment.defaultLimits,
    ),
    prefs,
  );
}

void main() {
  test('rate limiter queues extra requests and respects priority', () async {
    final l = RateLimiter(
      maxRequests: 2,
      window: const Duration(milliseconds: 300),
    );
    final order = <String>[];
    final sw = Stopwatch()..start();
    await Future.wait([
      l.acquire().then((_) => order.add('a')),
      l.acquire().then((_) => order.add('b')),
      l.acquire(RequestPriority.low).then((_) => order.add('low')),
      l.acquire(RequestPriority.high).then((_) => order.add('high')),
    ]);
    expect(order.take(2), ['a', 'b']);
    expect(order.sublist(2), ['high', 'low']); // high обійшов low у черзі
    expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(280)); // чекали вікно
  });

  test('cool-down after 429 delays next request', () async {
    final l = RateLimiter(maxRequests: 10, window: const Duration(seconds: 1));
    l.coolDown(const Duration(milliseconds: 250));
    final sw = Stopwatch()..start();
    expect(await l.acquire(), isTrue);
    expect(sw.elapsedMilliseconds, greaterThanOrEqualTo(240));
  });

  test('separate Dio instances with own base URL and key placement', () async {
    final (e, _) = await env();
    final w = ApiClientFactory.createWeatherClient(e);
    final n = ApiClientFactory.createNewsClient(e);
    final s = ApiClientFactory.createStocksClient(e);
    expect({
      w.options.baseUrl,
      n.options.baseUrl,
      s.options.baseUrl,
    }, hasLength(3));
    final r = await w.get<Map<String, dynamic>>(
      '/weather',
      queryParameters: {'q': 'Kyiv'},
    );
    expect(r.requestOptions.queryParameters['appid'], isNotNull);
    final rn = await n.get<Map<String, dynamic>>(
      '/top-headlines',
      queryParameters: {'category': 'science'},
    );
    expect(rn.requestOptions.headers['X-Api-Key'], isNotNull);
  });

  test('models parse demo responses in real API formats', () async {
    final (e, _) = await env();
    final weather = WeatherService(ApiClientFactory.createWeatherClient(e));
    final now = await weather.current('Lviv');
    expect(now.city, 'Lviv');
    final f = await weather.forecast('Odesa');
    expect(f.points, hasLength(40));
    expect(f.daily.length, inInclusiveRange(5, 6));
    final news = await NewsService(ApiClientFactory.createNewsClient(e))
        .feed(['technology', 'science']);
    expect(
      news.map((a) => a.sourceName).toSet().length,
      greaterThan(2),
    ); // різні джерела
    final q = await StocksService(ApiClientFactory.createStocksClient(e))
        .quote('AAPL');
    expect(q.symbol, 'AAPL');
    expect(q.price, greaterThan(0));
  });

  test('retry with exponential backoff, then centralized ApiError', () async {
    final (e, _) = await env();
    e.keys.setMockMode(ApiKind.weather, MockMode.serverError);
    final dio = ApiClientFactory.createWeatherClient(e);
    await expectLater(
      dio.get<dynamic>('/weather', queryParameters: {'q': 'Kyiv'}),
      throwsA(
        isA<DioException>().having(
          (x) => x.error,
          'error',
          isA<ApiError>().having((a) => a.type, 'type', ApiErrorType.server),
        ),
      ),
    );
    expect(e.analytics.stats[ApiKind.weather]!.retries, 3);
    expect(e.analytics.stats[ApiKind.weather]!.requests, 4);
  });

  test('404 is not retried', () async {
    final (e, _) = await env();
    final dio = ApiClientFactory.createWeatherClient(e);
    await expectLater(
      dio.get<dynamic>('/weather', queryParameters: {'q': 'Atlantis'}),
      throwsA(isA<DioException>()),
    );
    expect(e.analytics.stats[ApiKind.weather]!.retries, 0);
  });

  test('JWT: login, expired access token is refreshed automatically', () async {
    final (e, _) = await env();
    final server = BackendDemoServer(
      e.keys,
      accessTtl: const Duration(seconds: 1),
    );
    final backend = BackendService(
      ApiClientFactory.createBackendClient(e, server: server),
    );
    final (access, refresh) = await backend.login('student', 'flutter2026');
    await e.tokens.save(access, refresh);
    expect(Jwt.verify(access, BackendDemoServer.secret)!['sub'], 'student');
    expect(await backend.watchlist(), contains('AAPL'));
    await Future<void>.delayed(
      const Duration(milliseconds: 1200),
    ); // токен прострочився
    expect(await backend.watchlist(), contains('AAPL'));
    expect(
      e.analytics.stats[ApiKind.backend]!.tokenRefreshes,
      greaterThanOrEqualTo(1),
    );
    expect(e.tokens.access, isNot(access));
  });

  test('wrong password -> 401 unauthorized', () async {
    final (e, _) = await env();
    final backend = BackendService(ApiClientFactory.createBackendClient(e));
    await expectLater(
      backend.login('student', 'nope'),
      throwsA(isA<DioException>()),
    );
  });

  AggregatorProvider aggregator(ApiEnvironment e, SharedPreferences prefs) =>
      AggregatorProvider(
        weatherApi: WeatherService(ApiClientFactory.createWeatherClient(e)),
        newsApi: NewsService(ApiClientFactory.createNewsClient(e)),
        stocksApi: StocksService(ApiClientFactory.createStocksClient(e)),
        backend: BackendService(ApiClientFactory.createBackendClient(e)),
        cache: CacheStore(prefs),
        analytics: e.analytics,
      );

  test(
    'refresh all in parallel; partial failure uses cache, others still work',
    () async {
      final (e, prefs) = await env();
      final a = aggregator(e, prefs)..watchlist = ['AAPL', 'MSFT'];
      await a.refreshAll();
      expect(a.weather.hasData && a.news.hasData && a.stocks.hasData, isTrue);
      final firstTemp = a.weather.data!.temp;

      // News API «падає»: інші секції оновлюються, новини - з кешу.
      e.keys.setMockMode(ApiKind.news, MockMode.serverError);
      await a.refreshAll();
      expect(a.news.error, isNotNull);
      expect(a.news.fromCache, isTrue);
      expect(a.news.data, isNotEmpty);
      expect(a.weather.error, isNull);
      expect(a.weather.data!.temp, firstTemp);
      expect(a.stocks.error, isNull);
      expect(e.analytics.stats[ApiKind.news]!.cacheFallbacks, 1);
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'Alpha Vantage "Note" limit becomes 429 -> cool-down + retry succeeds',
    () async {
      final (e, _) = await env(
        limits: {
          ...ApiEnvironment.defaultLimits,
          ApiKind.stocks: (
            100,
            const Duration(seconds: 1),
          ), // клієнтський ліміт вимкнено
        },
      );
      final stocks = StocksService(ApiClientFactory.createStocksClient(e));
      // Сервер пропускає 8 запитів за 10 с; 10-й отримає Note -> 429 -> cool-down 6 с -> повтор.
      final quotes = await Future.wait(
        [
          'AAPL',
          'MSFT',
          'GOOGL',
          'AMZN',
          'NVDA',
          'TSLA',
          'META',
          'IBM',
          'NFLX',
          'INTC',
        ].map(stocks.quote),
      );
      expect(quotes, hasLength(10));
      expect(e.analytics.stats[ApiKind.stocks]!.retries, greaterThan(0));
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
