import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/analytics.dart';
import 'core/api_client_factory.dart';
import 'core/api_keys.dart';
import 'core/auth.dart';
import 'core/cache_store.dart';
import 'screens/home_shell.dart';
import 'screens/login_screen.dart';
import 'services/services.dart';
import 'state/aggregator_provider.dart';
import 'state/auth_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('uk');
  final prefs = await SharedPreferences.getInstance();

  final keys = ApiKeyStore(prefs);
  final env = ApiEnvironment(keys: keys, tokens: TokenStore(prefs));

  // Окремий Dio для кожного API.
  final backend = BackendService(ApiClientFactory.createBackendClient(env));
  final auth = AuthProvider(backend, env.tokens);
  env.onSessionExpired = auth.sessionExpired;

  final aggregator = AggregatorProvider(
    weatherApi: WeatherService(ApiClientFactory.createWeatherClient(env)),
    newsApi: NewsService(ApiClientFactory.createNewsClient(env)),
    stocksApi: StocksService(ApiClientFactory.createStocksClient(env)),
    backend: backend,
    cache: CacheStore(prefs),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: keys),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: aggregator),
        ChangeNotifierProvider.value(value: ApiAnalytics.instance),
        Provider.value(value: env),
      ],
      child: const AggregatorApp(),
    ),
  );
}

class AggregatorApp extends StatelessWidget {
  const AggregatorApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Multi-API Aggregator',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo),
      useMaterial3: true,
    ),
    home: Consumer<AuthProvider>(
      builder: (_, auth, _) => auth.status == AuthStatus.loggedIn
          ? const HomeShell()
          : const LoginScreen(),
    ),
  );
}
