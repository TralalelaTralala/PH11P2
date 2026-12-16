double _d(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('$v'.replaceAll('%', '')) ?? 0;

/// Поточна погода (OpenWeatherMap /weather).
class WeatherNow {
  final String city;
  final double temp;
  final double feelsLike;
  final int humidity;
  final int pressure;
  final double wind;
  final String description;
  final String icon;
  final DateTime time;

  const WeatherNow({
    required this.city,
    required this.temp,
    required this.feelsLike,
    required this.humidity,
    required this.pressure,
    required this.wind,
    required this.description,
    required this.icon,
    required this.time,
  });

  factory WeatherNow.fromJson(Map<String, dynamic> j) {
    final w = (j['weather'] as List).first as Map<String, dynamic>;
    final m = j['main'] as Map<String, dynamic>;
    return WeatherNow(
      city: j['name'] as String,
      temp: _d(m['temp']),
      feelsLike: _d(m['feels_like']),
      humidity: (m['humidity'] as num).toInt(),
      pressure: (m['pressure'] as num).toInt(),
      wind: _d((j['wind'] as Map<String, dynamic>)['speed']),
      description: w['description'] as String,
      icon: w['icon'] as String,
      time: DateTime.fromMillisecondsSinceEpoch(
        (j['dt'] as num).toInt() * 1000,
      ),
    );
  }

  /// Формат OWM, щоб кеш читався тим самим fromJson.
  Map<String, dynamic> toJson() => {
    'name': city,
    'dt': time.millisecondsSinceEpoch ~/ 1000,
    'main': {
      'temp': temp,
      'feels_like': feelsLike,
      'humidity': humidity,
      'pressure': pressure,
    },
    'wind': {'speed': wind},
    'weather': [
      {'description': description, 'icon': icon},
    ],
  };
}

/// Точка прогнозу (OpenWeatherMap /forecast, крок 3 години).
class ForecastPoint {
  final DateTime time;
  final double temp;
  final String description;
  final String icon;
  const ForecastPoint(this.time, this.temp, this.description, this.icon);

  factory ForecastPoint.fromJson(Map<String, dynamic> j) {
    final w = (j['weather'] as List).first as Map<String, dynamic>;
    return ForecastPoint(
      DateTime.fromMillisecondsSinceEpoch((j['dt'] as num).toInt() * 1000),
      _d((j['main'] as Map<String, dynamic>)['temp']),
      w['description'] as String,
      w['icon'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'dt': time.millisecondsSinceEpoch ~/ 1000,
    'main': {'temp': temp},
    'weather': [
      {'description': description, 'icon': icon},
    ],
  };
}

class Forecast {
  final String city;
  final List<ForecastPoint> points;
  const Forecast(this.city, this.points);

  factory Forecast.fromJson(Map<String, dynamic> j) =>
      Forecast((j['city'] as Map<String, dynamic>)['name'] as String, [
        for (final p in j['list'] as List)
          ForecastPoint.fromJson(p as Map<String, dynamic>),
      ]);

  Map<String, dynamic> toJson() => {
    'city': {'name': city},
    'list': [for (final p in points) p.toJson()],
  };

  /// Мін / макс по днях.
  List<(DateTime, double, double, String)> get daily {
    final byDay = <DateTime, List<ForecastPoint>>{};
    for (final p in points) {
      byDay
          .putIfAbsent(
            DateTime(p.time.year, p.time.month, p.time.day),
            () => [],
          )
          .add(p);
    }
    return [
      for (final e in byDay.entries)
        (
          e.key,
          e.value.map((p) => p.temp).reduce((a, b) => a < b ? a : b),
          e.value.map((p) => p.temp).reduce((a, b) => a > b ? a : b),
          e.value[e.value.length ~/ 2].icon,
        ),
    ];
  }
}

/// Стаття (NewsAPI /top-headlines).
class Article {
  final String sourceId;
  final String sourceName;
  final String title;
  final String description;
  final String url;
  final DateTime publishedAt;
  final String category;

  const Article({
    required this.sourceId,
    required this.sourceName,
    required this.title,
    required this.description,
    required this.url,
    required this.publishedAt,
    required this.category,
  });

  factory Article.fromJson(Map<String, dynamic> j, {String category = ''}) {
    final s = j['source'] as Map<String, dynamic>? ?? {};
    return Article(
      sourceId: (s['id'] as String?) ?? (s['name'] as String? ?? '?'),
      sourceName: (s['name'] as String?) ?? '?',
      title: j['title'] as String? ?? '',
      description: j['description'] as String? ?? '',
      url: j['url'] as String? ?? '',
      publishedAt:
          DateTime.tryParse(j['publishedAt'] as String? ?? '') ??
          DateTime.now(),
      category: (j['category'] as String?) ?? category,
    );
  }

  Map<String, dynamic> toJson() => {
    'source': {'id': sourceId, 'name': sourceName},
    'title': title,
    'description': description,
    'url': url,
    'publishedAt': publishedAt.toIso8601String(),
    'category': category,
  };
}

/// Котирування (Alpha Vantage GLOBAL_QUOTE).
class StockQuote {
  final String symbol;
  final double price;
  final double change;
  final double changePercent;
  final String latestDay;

  const StockQuote(
    this.symbol,
    this.price,
    this.change,
    this.changePercent,
    this.latestDay,
  );

  factory StockQuote.fromJson(Map<String, dynamic> j) {
    final q = (j['Global Quote'] ?? j) as Map<String, dynamic>;
    if (q.isEmpty) throw const FormatException('Невідомий тікер');
    return StockQuote(
      q['01. symbol'] as String,
      _d(q['05. price']),
      _d(q['09. change']),
      _d(q['10. change percent']),
      q['07. latest trading day'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'Global Quote': {
      '01. symbol': symbol,
      '05. price': '$price',
      '09. change': '$change',
      '10. change percent': '$changePercent%',
      '07. latest trading day': latestDay,
    },
  };
}

/// Денні ціни закриття (Alpha Vantage TIME_SERIES_DAILY).
List<(DateTime, double)> parseDailySeries(Map<String, dynamic> j) {
  final s = j['Time Series (Daily)'] as Map<String, dynamic>? ?? {};
  final out = [
    for (final e in s.entries)
      (
        DateTime.parse(e.key),
        _d((e.value as Map<String, dynamic>)['4. close']),
      ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return out;
}
