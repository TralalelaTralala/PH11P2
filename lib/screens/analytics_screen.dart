import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/analytics.dart';
import '../core/api_client_factory.dart';
import '../core/api_kind.dart';
import '../state/auth_provider.dart';

/// Analytics per API + журнал останніх запитів.
class AnalyticsScreen extends StatelessWidget {
  const AnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final an = context.watch<ApiAnalytics>();
    final env = context.read<ApiEnvironment>();
    final auth = context.watch<AuthProvider>();
    final exp = auth.accessExpiresAt;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Аналітика API'),
        actions: [
          IconButton(
            tooltip: 'Скинути',
            icon: const Icon(Icons.restart_alt),
            onPressed: an.reset,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          for (final k in ApiKind.values)
            _apiCard(context, k, an.stats[k]!, env),
          if (exp != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.key),
                title: const Text('JWT access-токен'),
                subtitle: Text(
                  'Дійсний до ${DateFormat('HH:mm:ss').format(exp)} · '
                  'оновлень: ${an.stats[ApiKind.backend]!.tokenRefreshes}',
                ),
              ),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              'Останні запити',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final r in an.log.take(30))
            ListTile(
              dense: true,
              leading: Icon(r.api.icon, color: r.api.color, size: 20),
              title: Text(
                '${r.method} ${r.path}',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
              subtitle: Text(
                '${DateFormat('HH:mm:ss').format(r.at)} · ${r.ms} мс${r.error != null ? ' · ${r.error}' : ''}',
              ),
              trailing: Text(
                '${r.status ?? '-'}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: r.error == null
                      ? Colors.green.shade700
                      : Colors.red.shade700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _apiCard(
    BuildContext context,
    ApiKind k,
    ApiStats s,
    ApiEnvironment env,
  ) {
    final l = env.limiters[k]!;
    Widget cell(String v, String label) => Expanded(
      child: Column(
        children: [
          Text(
            v,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(k.icon, color: k.color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    k.provider,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  'ліміт ${l.maxRequests}/${l.window.inSeconds} с',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                cell('${s.requests}', 'запитів'),
                cell('${s.successRate.toStringAsFixed(0)}%', 'успішних'),
                cell('${s.avgLatency.toStringAsFixed(0)} мс', 'сер. час'),
                cell('${s.errors}', 'помилок'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                cell('${s.retries}', 'повторів'),
                cell('${s.rateLimitWaits}', 'очікувань ліміту'),
                cell('${s.cacheFallbacks}', 'з кешу'),
                cell('${s.queued}', 'у черзі'),
              ],
            ),
            if (s.lastError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Остання помилка: ${s.lastError}',
                  style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
