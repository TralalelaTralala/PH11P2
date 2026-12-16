# 🌐 Multi-API Aggregator (Flutter + dio)

**Практична робота 11 (Частина 2): Розширені можливості мережевої взаємодії. Варіант 5: Multi-API Aggregator**

**Назва додатку:** Multi-API Aggregator<br>
**Варіант:** 5 - Multi-API Aggregator<br>
**API:** OpenWeatherMap (погода), NewsAPI (новини), Alpha Vantage (акції) + власний бекенд з JWT

## Опис

Застосунок обʼєднує три різні API на одному дашборді: погоду з прогнозом, стрічку новин з різних
джерел і watchlist акцій. Для кожного API створюється окремий клієнт `dio` зі своїм base URL,
заголовками, ключем і обробкою помилок. Дані завантажуються паралельно через `Future.wait`, у кожного
API власний стан: якщо один сервіс падає, інші продовжують працювати, а для зламаного показуються
останні збережені дані з позначкою часу.

Запити проходять через ланцюжок інтерсепторів: ключ API, rate limiting з чергою за пріоритетом,
аналітика (request + response), повтор з експоненційною затримкою і централізоване перетворення
`DioException` на `ApiError`. Вхід у застосунок виконується через JWT: access-токен живе 40 секунд і
оновлюється автоматично через refresh-токен. Стан керується через `Provider`.

**Справжні і демо-API.** Погода береться зі справжнього OpenWeatherMap (безкоштовний ключ
передається через `--dart-define-from-file=keys.local.json`). Для NewsAPI і Alpha Vantage ключів
немає, тому ці два API працюють через демо-сервер, який відповідає JSON у точному форматі
справжніх сервісів, з затримкою мережі, лімітами і можливістю імітувати збої. Ключ, введений у
налаштуваннях або в `keys.local.json`, перемикає відповідний API на справжній сервер без змін у
коді. Угорі екрана завжди видно, які API справжні: «Справжні API: OpenWeatherMap · інші - демо».

## Скріншоти

| Вхід (JWT) | Дашборд | Погода | Новини |
|------------|---------|--------|--------|
| ![](screenshots/1_login.png) | ![](screenshots/2_dashboard.png) | ![](screenshots/3_weather.png) | ![](screenshots/4_news.png) |

| Акції: черга rate limiter | Графік акції | Налаштування | Partial failure + кеш | Аналітика |
|---------------------------|--------------|--------------|-----------------------|-----------|
| ![](screenshots/5_stocks_queue.png) | ![](screenshots/6_stock_detail.png) | ![](screenshots/7_settings.png) | ![](screenshots/8_partial_failure.png) | ![](screenshots/9_analytics.png) |


## Функції

**Загальні вимоги**
- [x] HTTP-клієнт `dio`
- [x] Request і response interceptors (ключі, rate limit, аналітика, retry, помилки, JWT)
- [x] Централізована обробка помилок з `DioException` → `ApiError` (таймаут, мережа, 401/403, 404, 429, 5xx, JSON)
- [x] Авторизація JWT: login → access + refresh, `Authorization: Bearer`, проактивне оновлення і refresh на 401 (`QueuedInterceptor`)
- [x] State management: `Provider` (`AuthProvider`, `AggregatorProvider`, `ApiAnalytics`, `ApiKeyStore`)

**1. Multiple Dio Instances**
- [x] `ApiClientFactory.createWeatherClient / createNewsClient / createStocksClient / createBackendClient`
- [x] Різні base URL і заголовки; ключ: OpenWeatherMap `?appid=`, NewsAPI `X-Api-Key`, Alpha Vantage `?apikey=`
- [x] Per-API error handling і власні ліміти

**2. Data Aggregation**
- [x] Дашборд з даними з усіх API
- [x] Паралельні запити через `Future.wait` (і всередині: кілька категорій новин, кілька тікерів)
- [x] Обʼєднання і показ: погода + прогноз, новини з різних джерел за датою, котирування

**3. Rate Limiting**
- [x] `RateLimitInterceptor` на основі sliding-window `RateLimiter`
- [x] Черга запитів при досягненні ліміту (кількість у черзі видно в UI)
- [x] Retry after cool-down: пауза після 429 (`Retry-After`); відповідь Alpha Vantage з полем `Note` перетворюється на 429

**4. Features**
- [x] News feed з різних джерел: категорії + фільтр за джерелом
- [x] Weather forecast: поточна погода, погодинно (3 год) і на 5 днів, вибір міста
- [x] Stock watchlist: додати / видалити (свайп), зберігається на бекенді (JWT), графік за 30 днів
- [x] Refresh all + pull-to-refresh

**5. Error Handling**
- [x] Per-API error states (своя помилка і кнопка «Повторити» в кожній секції)
- [x] Fallback до кешованих даних з часом збереження
- [x] Partial failure: один API падає, інші працюють

**Додаткові вимоги**
- [x] API key management: ключі не в коді, а в налаштуваннях або `--dart-define-from-file=keys.local.json` (файл у `.gitignore`)
- [x] Retry with exponential backoff: 400 → 800 → 1600 мс + jitter, лише для GET і тимчасових помилок
- [x] Request prioritization: пріоритети high / normal / low у черзі rate limiter (поточна погода > котирування > новини)
- [x] Analytics per API: запити, % успіху, середній час, помилки, повтори, очікування ліміту, fallback до кешу, оновлення JWT, журнал запитів
- [x] 10 автотестів

## Запуск

Потрібен Flutter SDK 3.x. Команди нижче виконуйте з кореневої папки проєкту.

```powershell
flutter pub get
flutter run
```

Демо-бекенд: логін **student**, пароль **flutter2026**.

Щоб погода (і за наявності ключів новини та акції) йшла зі справжніх API, скопіюйте
`keys.example.json` у `keys.local.json`, впишіть ключі і запустіть:

```powershell
flutter run --dart-define-from-file=keys.local.json
```

Або введіть ключі в «Налаштування → API-ключі» і вимкніть демо-режим. Тести: `flutter test`.

## Технічні деталі

**Пакети:** `dio`, `provider`, `shared_preferences`, `crypto` (підпис JWT HS256), `intl`.

**Архітектура**

```
UI (screens) <- Provider: AuthProvider, AggregatorProvider, ApiAnalytics, ApiKeyStore
        |
Services: WeatherService · NewsService · StocksService · BackendService
        |
ApiClientFactory: окремий Dio на кожен API
   interceptors: ApiKey -> RateLimit -> Analytics -> Retry -> Error  (+ Auth для бекенду)
        |
SwitchingAdapter: справжній API (є ключ) або демо-сервер (той самий формат JSON)
```

```
lib/
├── main.dart                       # створення клієнтів, MultiProvider
├── core/
│   ├── api_client_factory.dart     # ApiClientFactory, ApiEnvironment, SwitchingAdapter
│   ├── interceptors.dart           # ApiKey, Analytics, RateLimit, Retry, Error
│   ├── rate_limiter.dart           # sliding window + черга з пріоритетом + cool-down
│   ├── auth.dart                   # TokenStore, AuthInterceptor (JWT refresh)
│   ├── jwt.dart                    # створення і перевірка JWT HS256
│   ├── api_error.dart              # ApiError, DioException -> ApiError
│   ├── analytics.dart              # статистика per API, журнал запитів
│   ├── cache_store.dart            # кеш для fallback
│   └── api_keys.dart               # API key management, демо-режим, імітація збоїв
├── mock/                           # демо-сервери OpenWeatherMap / NewsAPI / Alpha Vantage / бекенд
├── models/models.dart              # WeatherNow, Forecast, Article, StockQuote (fromJson / toJson)
├── services/services.dart
├── state/                          # AuthProvider, AggregatorProvider
└── screens/                        # вхід, огляд, погода, новини, акції, аналітика, налаштування
```

## Труднощі та рішення

| Проблема | Рішення |
|----------|---------|
| Немає ключів NewsAPI і Alpha Vantage; новий ключ OpenWeatherMap перші години повертав 401 | Демо-сервери у форматі справжніх API за тим самим `dio`; після активації ключа погода йде зі справжнього OpenWeatherMap без змін у коді |
| Ключі не можна хардкодити | `SharedPreferences` або `--dart-define-from-file`, `keys.local.json` у `.gitignore`, у UI ключ замаскований |
| Alpha Vantage при ліміті повертає 200, а не 429 | `AlphaVantageLimitInterceptor` перетворює відповідь з `Note` на 429 → cool-down і повтор |
| Повтори зʼїдали ліміт NewsAPI і новини довго вантажились | Повтор лише для тимчасових помилок і GET, ліміт підібрано так, щоб черга не блокувала UI |
| Паралельні запити при простроченому токені оновлювали б його кілька разів | `AuthInterceptor` - `QueuedInterceptor`, refresh робить окремий `Dio` без інтерсептора |
| Один зламаний API не повинен ламати дашборд | Кожна секція має власний `Section` стан; `Future.wait` над функціями, що самі ловлять помилки |
| Показати fallback до кешу і збої на демо | Налаштування «Імітація збоїв» (503, таймаут, 429) для кожного API |
| Перевірити все без мережі | 10 тестів на демо-серверах: черга з пріоритетом, cool-down, backoff, JWT refresh, partial failure |

## Посилання

- Відео: [переглянути демо](demo/demo.webm)

## 🤖 Декларація використання ШІ

- **Інструмент:** ChatGPT.
- **Мета використання:** ChatGPT використовувався як допоміжний інструмент: допоміг розібраться в окремих частинах роботи та підготувати текст README. Основну частину Flutter-застосунку, його архітектуру, інтеграцію API та перевірку реалізував самостійно.
- **Текстовий запит:** «Ознайомся з роботою PH11_2 і допоможи оформити README: опиши призначення застосунку, його функції, структуру, запуск і використані технології».
- **Фрагменти згенерованого контенту:** ChatGPT допоміг сформулювати та впорядкувати текстові описи у README, зокрема розділи про функції, архітектуру, запуск і технічні рішення, деяка частина коду.
- **Власне доопрацювання та перевірка:** Самостійно розробив основну частину застосунку, інтегрував API та перевірив його основні сценарії. Використав підказки ChatGPT лише для оформлення документації та виправлення багів.
