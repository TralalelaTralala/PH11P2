import 'package:flutter/foundation.dart';

import '../core/analytics.dart';
import '../core/api_error.dart';
import '../core/api_kind.dart';
import '../core/cache_store.dart';
import '../core/interceptors.dart';
import '../models/models.dart';
import '../services/services.dart';

/// Стан однієї секції (per-API state).
class Section<T> {
  T? data;
  ApiError? error;
  bool loading = false;
  bool fromCache = false;
  DateTime? updatedAt;

  bool get hasData => data != null;
}

/// Агрегатор: дані з усіх API, паралельне оновлення, fallback до кешу.
class AggregatorProvider extends ChangeNotifier {
  final WeatherService weatherApi;
  final NewsService newsApi;
  final StocksService stocksApi;
  final BackendService backend;
  final CacheStore cache;
  final ApiAnalytics analytics;

  AggregatorProvider({
    required this.weatherApi,
    required this.newsApi,
    required this.stocksApi,
    required this.backend,
    required this.cache,
    ApiAnalytics? analytics,
  }) : analytics = analytics ?? ApiAnalytics.instance;

  static const allCategories = {
    'technology': 'Технології',
    'business': 'Бізнес',
    'science': 'Наука',
    'sports': 'Спорт',
  };

  String city = 'Kyiv';
  Set<String> categories = {'technology', 'business', 'science'};
  List<String> watchlist = [];

  final weather = Section<WeatherNow>();
  final forecast = Section<Forecast>();
  final news = Section<List<Article>>();
  final stocks = Section<List<StockQuote>>();

  int? lastRefreshMs;
  bool refreshing = false;

  Section sectionFor(ApiKind k) => switch (k) {
    ApiKind.weather => weather,
    ApiKind.news => news,
    ApiKind.stocks => stocks,
    ApiKind.backend => stocks,
  };

  /// Завантаження секції: успіх -> кеш; помилка -> дані з кешу (якщо є).
  Future<void> _load<T>(
    Section<T> s,
    ApiKind api,
    String cacheKey,
    Future<T> Function() fetch,
    Object? Function(T) toJson,
    T Function(Object?) fromJson,
  ) async {
    s.loading = true;
    s.error = null;
    notifyListeners();
    try {
      final data = await fetch();
      s
        ..data = data
        ..fromCache = false
        ..updatedAt = DateTime.now();
      await cache.put(cacheKey, toJson(data));
    } catch (e) {
      s.error = toApiError(api, e);
      final cached = cache.get(cacheKey);
      if (cached != null) {
        try {
          s
            ..data = fromJson(cached.$1)
            ..fromCache = true
            ..updatedAt = cached.$2;
          analytics.cacheFallback(api);
        } catch (_) {}
      }
    } finally {
      s.loading = false;
      notifyListeners();
    }
  }

  Future<void> loadWeather() => Future.wait([
    _load<WeatherNow>(
      weather,
      ApiKind.weather,
      'weather.$city',
      () => weatherApi.current(city),
      (d) => d.toJson(),
      (j) => WeatherNow.fromJson(j as Map<String, dynamic>),
    ),
    _load<Forecast>(
      forecast,
      ApiKind.weather,
      'forecast.$city',
      () => weatherApi.forecast(city),
      (d) => d.toJson(),
      (j) => Forecast.fromJson(j as Map<String, dynamic>),
    ),
  ]);

  Future<void> loadNews() => _load<List<Article>>(
    news,
    ApiKind.news,
    'news.${(categories.toList()..sort()).join(',')}',
    () => newsApi.feed(categories.toList()),
    (d) => [for (final a in d) a.toJson()],
    (j) => [
      for (final a in j as List) Article.fromJson(a as Map<String, dynamic>),
    ],
  );

  Future<void> loadStocks() async {
    // Watchlist синхронізується з бекендом (JWT-запит) при кожному оновленні.
    try {
      watchlist = await backend.watchlist();
    } catch (_) {
      if (watchlist.isEmpty) watchlist = ['AAPL', 'MSFT'];
    }
    await _load<List<StockQuote>>(
      stocks,
      ApiKind.stocks,
      'stocks',
      // Кожне котирування - окремий запит; rate limiter ставить зайві в чергу.
      () => Future.wait(watchlist.map((s) => stocksApi.quote(s))),
      (d) => [for (final q in d) q.toJson()],
      (j) => [
        for (final q in j as List)
          StockQuote.fromJson(q as Map<String, dynamic>),
      ],
    );
  }

  /// Refresh all: паралельні запити до всіх API через Future.wait.
  /// Помилка одного API не зупиняє інші (partial failure).
  Future<void> refreshAll() async {
    if (refreshing) return;
    refreshing = true;
    notifyListeners();
    final sw = Stopwatch()..start();
    await Future.wait([loadWeather(), loadNews(), loadStocks()]);
    lastRefreshMs = sw.elapsedMilliseconds;
    refreshing = false;
    notifyListeners();
  }

  Future<void> setCity(String c) async {
    city = c;
    await loadWeather();
  }

  Future<void> toggleCategory(String c) async {
    if (categories.contains(c) && categories.length == 1) return;
    final next = {...categories};
    if (next.contains(c)) {
      next.remove(c);
    } else {
      next.add(c);
    }
    categories = next;
    await loadNews();
  }

  /// Додати тікер: перевірка через Alpha Vantage + збереження на бекенді (JWT).
  Future<void> addSymbol(String symbol) async {
    final s = symbol.trim().toUpperCase();
    if (s.isEmpty || watchlist.contains(s)) return;
    final q = await stocksApi.quote(
      s,
      priority: RequestPriority.high,
    ); // помилка -> до UI
    watchlist = await backend.saveWatchlist([...watchlist, s]);
    stocks.data = [...?stocks.data, q];
    await cache.put('stocks', [for (final x in stocks.data!) x.toJson()]);
    notifyListeners();
  }

  Future<void> removeSymbol(String symbol) async {
    watchlist = await backend.saveWatchlist(
      watchlist.where((s) => s != symbol).toList(),
    );
    stocks.data = stocks.data?.where((q) => q.symbol != symbol).toList();
    notifyListeners();
  }

  void reset() {
    watchlist = [];
    for (final s in [weather, forecast, news, stocks]) {
      s
        ..data = null
        ..error = null
        ..fromCache = false;
    }
    notifyListeners();
  }
}
