import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';

import '../core/api_keys.dart';
import '../core/api_kind.dart';
import '../core/jwt.dart';
import 'mock_server.dart';

int _seed(String s) =>
    s.codeUnits.fold(17, (a, c) => (a * 31 + c) & 0x7fffffff);

// ============================== OpenWeatherMap ==============================

/// Демо OpenWeatherMap: /data/2.5/weather і /data/2.5/forecast (той самий JSON).
class WeatherDemoServer extends MockServer {
  WeatherDemoServer(ApiKeyStore keys) : super(ApiKind.weather, keys, seed: 11);

  static const cities = {
    'kyiv': ('Kyiv', 50.45, 30.52, -1.0),
    'lviv': ('Lviv', 49.84, 24.03, -2.5),
    'odesa': ('Odesa', 46.48, 30.72, 3.0),
    'kharkiv': ('Kharkiv', 49.99, 36.23, -3.5),
    'dnipro': ('Dnipro', 48.46, 35.05, -0.5),
  };
  static const _conds = [
    (800, 'Clear', 'чисте небо', '01d'),
    (801, 'Clouds', 'невелика хмарність', '02d'),
    (803, 'Clouds', 'хмарно', '04d'),
    (600, 'Snow', 'невеликий сніг', '13d'),
    (500, 'Rain', 'невеликий дощ', '10d'),
    (701, 'Mist', 'туман', '50d'),
  ];

  Map<String, dynamic> _point(String city, DateTime t, double base) {
    final r = Random(_seed('$city${t.year}${t.month}${t.day}${t.hour}'));
    final daily = sin((t.hour - 9) / 24 * 2 * pi) * 3;
    final temp = double.parse(
      (base + daily + r.nextDouble() * 2 - 1).toStringAsFixed(1),
    );
    final c = _conds[r.nextInt(_conds.length)];
    return {
      'dt': t.millisecondsSinceEpoch ~/ 1000,
      'main': {
        'temp': temp,
        'feels_like': double.parse(
          (temp - 2 - r.nextDouble() * 2).toStringAsFixed(1),
        ),
        'temp_min': temp - 1,
        'temp_max': temp + 1,
        'pressure': 1005 + r.nextInt(20),
        'humidity': 60 + r.nextInt(35),
      },
      'weather': [
        {'id': c.$1, 'main': c.$2, 'description': c.$3, 'icon': c.$4},
      ],
      'wind': {
        'speed': double.parse((1 + r.nextDouble() * 7).toStringAsFixed(1)),
        'deg': r.nextInt(360),
      },
      'dt_txt': t.toIso8601String().replaceFirst('T', ' ').substring(0, 19),
    };
  }

  @override
  MockResponse handle(RequestOptions o) {
    final q = (o.queryParameters['q'] as String? ?? 'Kyiv')
        .split(',')
        .first
        .trim()
        .toLowerCase();
    final city = cities[q];
    if (city == null) {
      return const MockResponse(404, {
        'cod': '404',
        'message': 'city not found',
      });
    }
    final now = DateTime.now();
    if (o.path.endsWith('/weather')) {
      return MockResponse(200, {
        ..._point(q, now, city.$4),
        'coord': {'lat': city.$2, 'lon': city.$3},
        'name': city.$1,
        'sys': {'country': 'UA'},
        'cod': 200,
      });
    }
    if (o.path.endsWith('/forecast')) {
      final start = DateTime(
        now.year,
        now.month,
        now.day,
        (now.hour ~/ 3 + 1) * 3,
      );
      return MockResponse(200, {
        'cod': '200',
        'cnt': 40,
        'list': [
          for (var i = 0; i < 40; i++)
            _point(q, start.add(Duration(hours: 3 * i)), city.$4),
        ],
        'city': {'name': city.$1, 'country': 'UA'},
      });
    }
    return const MockResponse(404, {'message': 'not found'});
  }
}

// ================================= NewsAPI =================================

/// Демо NewsAPI: /v2/top-headlines?category= (формат NewsAPI).
/// Джерела і заголовки вигадані, з позначкою «демо».
class NewsDemoServer extends MockServer {
  NewsDemoServer(ApiKeyStore keys) : super(ApiKind.news, keys, seed: 23);

  static const _sources = {
    'technology': [
      ('tech-now', 'TechNow (демо)'),
      ('dev-digest', 'Dev Digest (демо)'),
    ],
    'business': [
      ('market-today', 'Ринок сьогодні (демо)'),
      ('fin-weekly', 'Фінанси тижня (демо)'),
    ],
    'science': [
      ('science-plus', 'Наука+ (демо)'),
      ('space-notes', 'Космічні нотатки (демо)'),
    ],
    'sports': [('sport-arena', 'Спорт-Арена (демо)')],
  };
  static const _titles = {
    'technology': [
      'Flutter отримав нову версію з пришвидшеним рендерингом',
      'Студенти створили застосунок для обліку оцінок на SQLite',
      'Дослідження: 70% мобільних застосунків використовують REST API',
      'Як працює rate limiting у сучасних API',
      'Dart 3 і sealed-класи: огляд для початківців',
    ],
    'business': [
      'Ринок мобільної розробки зріс за рік',
      'Стартапи все частіше обирають кросплатформну розробку',
      'Аналітики: попит на Flutter-розробників тримається високим',
      'Як компанії рахують вартість API-запитів',
    ],
    'science': [
      'Вчені спостерігали рідкісне явище в атмосфері',
      'Нова модель прогнозу погоди точніша на 12%',
      'Дослідники вивчили поведінку капібар у природі',
      'Телескоп зафіксував нову комету',
    ],
    'sports': [
      'Студентська ліга з кіберспорту стартує в грудні',
      'Зимовий марафон зібрав рекордну кількість учасників',
      'Тренери радять: як не кинути спорт взимку',
    ],
  };

  @override
  MockResponse handle(RequestOptions o) {
    if (!o.path.endsWith('/top-headlines')) {
      return const MockResponse(404, {'status': 'error'});
    }
    final cat = (o.queryParameters['category'] as String?) ?? 'technology';
    final titles = _titles[cat] ?? _titles['technology']!;
    final sources = _sources[cat] ?? _sources['technology']!;
    final now = DateTime.now().toUtc();
    final r = Random(_seed('$cat${now.day}'));
    final articles = [
      for (var i = 0; i < titles.length; i++)
        {
          'source': {
            'id': sources[i % sources.length].$1,
            'name': sources[i % sources.length].$2,
          },
          'author': 'Редакція (демо)',
          'title': titles[i],
          'description':
              'Демо-новина для навчального застосунку. ${titles[i]}. '
              'Текст згенеровано демо-сервером у форматі NewsAPI.',
          'url': 'https://example.com/demo/$cat/$i',
          'urlToImage': null,
          'publishedAt': now
              .subtract(Duration(minutes: 20 + r.nextInt(600)))
              .toIso8601String(),
          'content':
              'Повний текст демо-новини «${titles[i]}». Дані не є реальними.',
        },
    ];
    return MockResponse(200, {
      'status': 'ok',
      'totalResults': articles.length,
      'articles': articles,
    });
  }
}

// ============================== Alpha Vantage ==============================

/// Демо Alpha Vantage: function=GLOBAL_QUOTE і TIME_SERIES_DAILY.
/// Як і справжній сервіс, при перевищенні 5 запитів/хв повертає 200 з полем "Note".
class StocksDemoServer extends MockServer {
  StocksDemoServer(
    ApiKeyStore keys, {
    this.serverLimit = 8,
    this.serverWindow = const Duration(seconds: 10),
  }) : super(ApiKind.stocks, keys, seed: 31);

  final int serverLimit;
  final Duration serverWindow;
  final List<DateTime> _hits = [];

  static const base = {
    'AAPL': 196.4,
    'MSFT': 431.2,
    'GOOGL': 172.8,
    'AMZN': 186.5,
    'NVDA': 128.9,
    'TSLA': 242.1,
    'META': 512.3,
    'IBM': 211.7,
    'NFLX': 688.4,
    'INTC': 22.6,
  };

  double _price(String s, DateTime d) {
    final b = base[s] ?? 100.0;
    final r = Random(_seed('$s${d.year}${d.month}${d.day}'));
    final drift =
        sin(d.difference(DateTime(2026)).inDays / 9 + s.length) * 0.06;
    return b * (1 + drift + (r.nextDouble() - .5) * 0.03);
  }

  @override
  MockResponse handle(RequestOptions o) {
    final now = DateTime.now();
    _hits.removeWhere((t) => now.difference(t) > serverWindow);
    _hits.add(now);
    if (_hits.length > serverLimit) {
      return const MockResponse(200, {
        'Note': 'Thank you for using Alpha Vantage! Our standard API rate limit is 5 requests per minute (demo).',
      });
    }
    final fn = o.queryParameters['function'];
    final symbol = (o.queryParameters['symbol'] as String? ?? '').toUpperCase();
    if (!base.containsKey(symbol)) {
      return const MockResponse(200, {'Global Quote': <String, String>{}});
    }
    final today = DateTime(now.year, now.month, now.day);
    if (fn == 'GLOBAL_QUOTE') {
      final p = _price(symbol, today);
      final prev = _price(symbol, today.subtract(const Duration(days: 1)));
      final ch = p - prev;
      return MockResponse(200, {
        'Global Quote': {
          '01. symbol': symbol,
          '02. open': prev.toStringAsFixed(4),
          '03. high': (max(p, prev) * 1.01).toStringAsFixed(4),
          '04. low': (min(p, prev) * .99).toStringAsFixed(4),
          '05. price': p.toStringAsFixed(4),
          '06. volume': '${2000000 + Random(_seed(symbol)).nextInt(9000000)}',
          '07. latest trading day': today.toIso8601String().substring(0, 10),
          '08. previous close': prev.toStringAsFixed(4),
          '09. change': ch.toStringAsFixed(4),
          '10. change percent': '${(ch / prev * 100).toStringAsFixed(4)}%',
        },
      });
    }
    if (fn == 'TIME_SERIES_DAILY') {
      final series = <String, dynamic>{};
      for (var i = 0; i < 30; i++) {
        final d = today.subtract(Duration(days: i));
        final c = _price(symbol, d);
        series[d.toIso8601String().substring(0, 10)] = {
          '1. open': (c * .995).toStringAsFixed(4),
          '2. high': (c * 1.01).toStringAsFixed(4),
          '3. low': (c * .99).toStringAsFixed(4),
          '4. close': c.toStringAsFixed(4),
          '5. volume': '${3000000 + i * 1000}',
        };
      }
      return MockResponse(200, {
        'Meta Data': {'2. Symbol': symbol},
        'Time Series (Daily)': series,
      });
    }
    return const MockResponse(200, {
      'Error Message': 'Invalid API call (demo)',
    });
  }
}

// ============================ Backend (JWT) ============================

/// Демо-бекенд застосунку: логін, refresh, профіль і watchlist.
/// Видає справжні JWT (HS256) з коротким терміном дії.
class BackendDemoServer extends MockServer {
  BackendDemoServer(
    ApiKeyStore keys, {
    this.accessTtl = const Duration(seconds: 40),
  }) : super(
         ApiKind.backend,
         keys,
         seed: 41,
         minLatency: const Duration(milliseconds: 150),
         maxLatency: const Duration(milliseconds: 350),
       );

  static const secret = 'demo-secret-not-for-production';
  static const demoUser = 'student';
  static const demoPassword = 'flutter2026';

  final Duration accessTtl;
  final Map<String, List<String>> _watchlists = {
    demoUser: ['AAPL', 'MSFT', 'GOOGL', 'NVDA'],
  };
  final Set<String> _refreshTokens = {};

  Map<String, dynamic> _tokens(String user) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final access = Jwt.sign({
      'sub': user,
      'iat': now,
      'exp': now + accessTtl.inSeconds,
      'type': 'access',
    }, secret);
    final refresh = Jwt.sign({
      'sub': user,
      'iat': now,
      'exp': now + 7 * 24 * 3600,
      'type': 'refresh',
      'n': rnd.nextInt(1 << 30),
    }, secret);
    _refreshTokens.add(refresh);
    return {
      'accessToken': access,
      'refreshToken': refresh,
      'expiresIn': accessTtl.inSeconds,
    };
  }

  Map<String, dynamic> _json(RequestOptions o) => o.data is Map
      ? Map<String, dynamic>.from(o.data as Map)
      : (o.data is String
            ? jsonDecode(o.data as String) as Map<String, dynamic>
            : {});

  String? _auth(RequestOptions o) {
    final h = o.headers['Authorization'] as String?;
    if (h == null || !h.startsWith('Bearer ')) return null;
    final p = Jwt.verify(h.substring(7), secret);
    return p?['type'] == 'access' ? p!['sub'] as String : null;
  }

  @override
  MockResponse handle(RequestOptions o) {
    final path = o.path;
    if (path.endsWith('/auth/login') && o.method == 'POST') {
      final b = _json(o);
      if (b['username'] == demoUser && b['password'] == demoPassword) {
        return MockResponse(200, _tokens(demoUser));
      }
      return const MockResponse(401, {'message': 'Невірний логін або пароль'});
    }
    if (path.endsWith('/auth/refresh') && o.method == 'POST') {
      final t = _json(o)['refreshToken'] as String?;
      final p = t == null ? null : Jwt.verify(t, secret);
      if (p == null || !_refreshTokens.remove(t)) {
        return const MockResponse(401, {'message': 'invalid refresh token'});
      }
      return MockResponse(200, _tokens(p['sub'] as String));
    }
    final user = _auth(o);
    if (user == null) {
      return const MockResponse(401, {'message': 'token expired or invalid'});
    }
    if (path.endsWith('/me')) {
      return MockResponse(200, {
        'username': user,
        'name': 'Студент Демо',
        'city': 'Kyiv',
      });
    }
    if (path.endsWith('/watchlist')) {
      if (o.method == 'PUT') {
        _watchlists[user] = List<String>.from(_json(o)['symbols'] as List);
      }
      return MockResponse(200, {'symbols': _watchlists[user] ?? <String>[]});
    }
    return const MockResponse(404, {'message': 'not found'});
  }
}
