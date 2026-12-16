import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_keys.dart';
import '../core/api_kind.dart';
import '../state/aggregator_provider.dart';
import '../state/auth_provider.dart';
import '../widgets/common.dart';
import 'analytics_screen.dart';
import 'dashboard_screen.dart';
import 'news_screen.dart';
import 'settings_screen.dart';
import 'stocks_screen.dart';
import 'weather_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().loadProfile();
      context.read<AggregatorProvider>().refreshAll();
    });
  }

  static const _titles = ['Огляд', 'Погода', 'Новини', 'Акції'];

  @override
  Widget build(BuildContext context) {
    final keys = context.watch<ApiKeyStore>();
    final agg = context.watch<AggregatorProvider>();
    final real = [
      ApiKind.weather,
      ApiKind.news,
      ApiKind.stocks,
    ].where(keys.isReal).map((k) => k.provider).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_tab]),
        actions: [
          IconButton(
            tooltip: 'Оновити все',
            onPressed: agg.refreshing ? null : agg.refreshAll,
            icon: agg.refreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Аналітика API',
            icon: const Icon(Icons.analytics_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AnalyticsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Налаштування',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Вийти',
            icon: const Icon(Icons.logout),
            onPressed: () {
              agg.reset();
              context.read<AuthProvider>().logout();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(22),
          child: DemoBanner(
            real.isEmpty
                ? 'ДЕМО-ДАНІ: відповіді дає демо-сервер у форматі справжніх API'
                : 'Справжні API: ${real.join(', ')} · інші - демо',
          ),
        ),
      ),
      body: IndexedStack(
        index: _tab,
        children: [
          DashboardScreen(onOpen: (i) => setState(() => _tab = i)),
          const WeatherScreen(),
          const NewsScreen(),
          const StocksScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            label: 'Огляд',
          ),
          NavigationDestination(
            icon: Icon(Icons.cloud_outlined),
            label: 'Погода',
          ),
          NavigationDestination(icon: Icon(Icons.newspaper), label: 'Новини'),
          NavigationDestination(icon: Icon(Icons.show_chart), label: 'Акції'),
        ],
      ),
    );
  }
}
