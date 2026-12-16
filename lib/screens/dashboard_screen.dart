import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/analytics.dart';
import '../core/api_kind.dart';
import '../state/aggregator_provider.dart';
import '../state/auth_provider.dart';
import '../widgets/common.dart';

/// Dashboard: дані з усіх API на одному екрані.
class DashboardScreen extends StatelessWidget {
  final void Function(int tab) onOpen;
  const DashboardScreen({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AggregatorProvider>();
    final auth = context.watch<AuthProvider>();
    final stats = context.watch<ApiAnalytics>().stats;
    final ok = [
      a.weather,
      a.news,
      a.stocks,
    ].where((s) => s.hasData && s.error == null).length;

    return RefreshIndicator(
      onRefresh: a.refreshAll,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(Icons.hub_outlined, size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Привіт, ${auth.profile?['name'] ?? '…'}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          a.refreshing
                              ? 'Паралельне оновлення 3 API (Future.wait)…'
                              : 'Працюють $ok з 3 API'
                                    '${a.lastRefreshMs != null ? ' · оновлено за ${a.lastRefreshMs} мс' : ''}',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _card(
            context,
            ApiKind.weather,
            a.weather,
            a.loadWeather,
            1,
            _weather(context, a),
          ),
          _card(
            context,
            ApiKind.stocks,
            a.stocks,
            a.loadStocks,
            3,
            _stocks(context, a, stats[ApiKind.stocks]!),
          ),
          _card(
            context,
            ApiKind.news,
            a.news,
            a.loadNews,
            2,
            _news(context, a),
          ),
        ],
      ),
    );
  }

  Widget _card(
    BuildContext context,
    ApiKind api,
    Section s,
    Future<void> Function() retry,
    int tab,
    Widget body,
  ) => Card(
    child: InkWell(
      onTap: () => onOpen(tab),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionStatus(api: api, section: s, onRetry: retry),
            const SizedBox(height: 10),
            if (s.hasData)
              Opacity(opacity: s.fromCache ? .75 : 1, child: body)
            else if (s.loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Немає даних'),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _weather(BuildContext context, AggregatorProvider a) {
    final w = a.weather.data!;
    final days = a.forecast.data?.daily.take(4).toList() ?? [];
    return Row(
      children: [
        Icon(weatherIcon(w.icon), size: 48, color: ApiKind.weather.color),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              fmtTemp(w.temp),
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
            ),
            Text('${w.city} · ${w.description}'),
          ],
        ),
        const Spacer(),
        for (final d in days)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Column(
              children: [
                Text(
                  DateFormat('E', 'uk').format(d.$1),
                  style: const TextStyle(fontSize: 11),
                ),
                Icon(weatherIcon(d.$4), size: 18),
                Text(fmtTemp(d.$3), style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _stocks(
    BuildContext context,
    AggregatorProvider a,
    ApiStats st,
  ) => Column(
    children: [
      for (final q in a.stocks.data!)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: 64,
                child: Text(
                  q.symbol,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              Expanded(child: Text('\$${q.price.toStringAsFixed(2)}')),
              Text(
                '${q.change >= 0 ? '▲' : '▼'} ${q.changePercent.abs().toStringAsFixed(2)}%',
                style: TextStyle(
                  color: q.change >= 0
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                ),
              ),
            ],
          ),
        ),
      if (st.queued > 0)
        Text(
          'У черзі rate limiter: ${st.queued}',
          style: TextStyle(fontSize: 12, color: Colors.orange.shade800),
        ),
    ],
  );

  Widget _news(BuildContext context, AggregatorProvider a) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final n in a.news.data!.take(3))
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${n.sourceName}: ',
                  style: TextStyle(
                    color: ApiKind.news.color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextSpan(text: n.title),
              ],
            ),
          ),
        ),
    ],
  );
}
