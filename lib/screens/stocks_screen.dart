import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/analytics.dart';
import '../core/api_kind.dart';
import '../core/interceptors.dart';
import '../models/models.dart';
import '../state/aggregator_provider.dart';
import '../widgets/common.dart';

/// Stock watchlist: зберігається на бекенді (JWT), ціни з Alpha Vantage.
class StocksScreen extends StatelessWidget {
  const StocksScreen({super.key});

  Future<void> _add(BuildContext context) async {
    final ctrl = TextEditingController();
    final symbol = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Додати тікер'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Тікер',
            hintText: 'TSLA',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Додати'),
          ),
        ],
      ),
    );
    if (symbol == null || !context.mounted) return;
    try {
      await context.read<AggregatorProvider>().addSymbol(symbol);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(toApiError(ApiKind.stocks, e).message),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AggregatorProvider>();
    final st = context.watch<ApiAnalytics>().stats[ApiKind.stocks]!;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(context),
        icon: const Icon(Icons.add),
        label: const Text('Тікер'),
      ),
      body: RefreshIndicator(
        onRefresh: a.loadStocks,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
          children: [
            SectionStatus(
              api: ApiKind.stocks,
              section: a.stocks,
              onRetry: a.loadStocks,
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: ApiKind.stocks.color.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Rate limit: 5 запитів / 12 с (безкоштовний Alpha Vantage: 5 / хв). '
                'Зайві запити чекають у черзі${st.queued > 0 ? ' · зараз у черзі: ${st.queued}' : ''}. '
                'Очікувань: ${st.rateLimitWaits}.',
                style: const TextStyle(fontSize: 12),
              ),
            ),
            const SizedBox(height: 6),
            for (final q in a.stocks.data ?? const <StockQuote>[])
              Dismissible(
                key: ValueKey(q.symbol),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  color: Colors.red.shade100,
                  child: const Icon(Icons.delete_outline),
                ),
                onDismissed: (_) => a.removeSymbol(q.symbol),
                child: Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          (q.change >= 0 ? Colors.green : Colors.red)
                              .withValues(alpha: .12),
                      child: Icon(
                        q.change >= 0 ? Icons.trending_up : Icons.trending_down,
                        color: q.change >= 0
                            ? Colors.green.shade700
                            : Colors.red.shade700,
                      ),
                    ),
                    title: Text(
                      q.symbol,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text('Торговий день ${q.latestDay}'),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '\$${q.price.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${q.change >= 0 ? '+' : ''}${q.change.toStringAsFixed(2)} (${q.changePercent.toStringAsFixed(2)}%)',
                          style: TextStyle(
                            fontSize: 12,
                            color: q.change >= 0
                                ? Colors.green.shade700
                                : Colors.red.shade700,
                          ),
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => StockDetailScreen(quote: q),
                      ),
                    ),
                  ),
                ),
              ),
            if ((a.stocks.data ?? []).isNotEmpty)
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'Свайп вліво - видалити з watchlist',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Деталі акції: графік за 30 днів (TIME_SERIES_DAILY).
class StockDetailScreen extends StatefulWidget {
  final StockQuote quote;
  const StockDetailScreen({super.key, required this.quote});

  @override
  State<StockDetailScreen> createState() => _StockDetailScreenState();
}

class _StockDetailScreenState extends State<StockDetailScreen> {
  late Future<List<(DateTime, double)>> _future = context
      .read<AggregatorProvider>()
      .stocksApi
      .daily(widget.quote.symbol);

  @override
  Widget build(BuildContext context) {
    final q = widget.quote;
    final color = q.change >= 0 ? Colors.green.shade700 : Colors.red.shade700;
    return Scaffold(
      appBar: AppBar(title: Text(q.symbol)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '\$${q.price.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
          ),
          Text(
            '${q.change >= 0 ? '+' : ''}${q.change.toStringAsFixed(2)} (${q.changePercent.toStringAsFixed(2)}%)',
            style: TextStyle(color: color),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<(DateTime, double)>>(
            future: _future,
            builder: (context, s) {
              if (s.hasError) {
                return ErrorBanner(
                  error: toApiError(ApiKind.stocks, s.error!),
                  onRetry: () => setState(
                    () => _future = context
                        .read<AggregatorProvider>()
                        .stocksApi
                        .daily(q.symbol),
                  ),
                );
              }
              if (!s.hasData) {
                return const SizedBox(
                  height: 200,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final v = s.data!.map((e) => e.$2).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Ціна закриття за 30 днів (TIME_SERIES_DAILY)',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(height: 200, child: Sparkline(v, color: color)),
                  const SizedBox(height: 8),
                  Text(
                    'Мін \$${v.reduce((a, b) => a < b ? a : b).toStringAsFixed(2)} · '
                    'Макс \$${v.reduce((a, b) => a > b ? a : b).toStringAsFixed(2)}',
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
