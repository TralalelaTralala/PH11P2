import 'package:dio/dio.dart';

import '../core/api_kind.dart';
import '../core/interceptors.dart';
import '../models/models.dart';

Options _prio(RequestPriority p) => Options(extra: {kPriority: p});

/// OpenWeatherMap.
class WeatherService {
  final Dio dio;
  WeatherService(this.dio);

  Future<WeatherNow> current(
    String city, {
    RequestPriority priority = RequestPriority.high,
  }) async {
    final r = await dio.get<Map<String, dynamic>>(
      '/weather',
      queryParameters: {'q': city, 'units': 'metric', 'lang': 'ua'},
      options: _prio(priority),
    );
    return WeatherNow.fromJson(r.data!);
  }

  Future<Forecast> forecast(
    String city, {
    RequestPriority priority = RequestPriority.normal,
  }) async {
    final r = await dio.get<Map<String, dynamic>>(
      '/forecast',
      queryParameters: {'q': city, 'units': 'metric', 'lang': 'ua'},
      options: _prio(priority),
    );
    return Forecast.fromJson(r.data!);
  }
}

/// NewsAPI.
class NewsService {
  final Dio dio;
  NewsService(this.dio);

  Future<List<Article>> headlines(
    String category, {
    RequestPriority priority = RequestPriority.low,
  }) async {
    final r = await dio.get<Map<String, dynamic>>(
      '/top-headlines',
      queryParameters: {'category': category, 'pageSize': 20, 'language': 'en'},
      options: _prio(priority),
    );
    return [
      for (final a in r.data!['articles'] as List)
        Article.fromJson(a as Map<String, dynamic>, category: category),
    ];
  }

  /// Стрічка з кількох категорій/джерел: паралельно, потім обʼєднання.
  Future<List<Article>> feed(List<String> categories) async {
    final parts = await Future.wait(categories.map((c) => headlines(c)));
    return parts.expand((e) => e).toList()
      ..sort((a, b) => b.publishedAt.compareTo(a.publishedAt));
  }
}

/// Alpha Vantage.
class StocksService {
  final Dio dio;
  StocksService(this.dio);

  Future<StockQuote> quote(
    String symbol, {
    RequestPriority priority = RequestPriority.normal,
  }) async {
    final r = await dio.get<Map<String, dynamic>>(
      '/query',
      queryParameters: {'function': 'GLOBAL_QUOTE', 'symbol': symbol},
      options: _prio(priority),
    );
    return StockQuote.fromJson(r.data!);
  }

  Future<List<(DateTime, double)>> daily(String symbol) async {
    final r = await dio.get<Map<String, dynamic>>(
      '/query',
      queryParameters: {
        'function': 'TIME_SERIES_DAILY',
        'symbol': symbol,
        'outputsize': 'compact',
      },
      options: _prio(RequestPriority.low),
    );
    return parseDailySeries(r.data!);
  }
}

/// Бекенд застосунку (JWT).
class BackendService {
  final Dio dio;
  BackendService(this.dio);

  Future<(String access, String refresh)> login(
    String username,
    String password,
  ) async {
    final r = await dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'username': username, 'password': password},
    );
    return (
      r.data!['accessToken'] as String,
      r.data!['refreshToken'] as String,
    );
  }

  Future<Map<String, dynamic>> me() async =>
      (await dio.get<Map<String, dynamic>>('/me')).data!;

  Future<List<String>> watchlist() async => List<String>.from(
    (await dio.get<Map<String, dynamic>>('/watchlist')).data!['symbols']
        as List,
  );

  Future<List<String>> saveWatchlist(List<String> symbols) async =>
      List<String>.from(
        (await dio.put<Map<String, dynamic>>(
              '/watchlist',
              data: {'symbols': symbols},
            )).data!['symbols']
            as List,
      );
}
