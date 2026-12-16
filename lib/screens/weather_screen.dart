import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_kind.dart';
import '../mock/demo_servers.dart';
import '../state/aggregator_provider.dart';
import '../widgets/common.dart';

/// Weather forecast: поточна погода, погодинно (крок 3 год) і по днях.
class WeatherScreen extends StatelessWidget {
  const WeatherScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AggregatorProvider>();
    final w = a.weather.data;
    final f = a.forecast.data;
    return RefreshIndicator(
      onRefresh: a.loadWeather,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final c in WeatherDemoServer.cities.values)
                ChoiceChip(
                  label: Text(c.$1),
                  selected: a.city == c.$1,
                  onSelected: (_) => a.setCity(c.$1),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SectionStatus(
            api: ApiKind.weather,
            section: a.weather,
            onRetry: a.loadWeather,
          ),
          if (w != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(
                      weatherIcon(w.icon),
                      size: 64,
                      color: ApiKind.weather.color,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            w.city,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            fmtTemp(w.temp),
                            style: const TextStyle(
                              fontSize: 40,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${w.description}, відчувається як ${fmtTemp(w.feelsLike)}',
                          ),
                          Text(
                            'Вологість ${w.humidity}% · вітер ${w.wind} м/с · ${w.pressure} гПа',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (f != null) ...[
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(
                'Найближчі години',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            SizedBox(
              height: 104,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: 12,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final p = f.points[i];
                  return Container(
                    width: 64,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: ApiKind.weather.color.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          DateFormat('HH:mm').format(p.time),
                          style: const TextStyle(fontSize: 12),
                        ),
                        Icon(weatherIcon(p.icon), color: ApiKind.weather.color),
                        Text(
                          fmtTemp(p.temp),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 12, 4, 6),
              child: Text(
                'Прогноз на 5 днів',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            Card(
              child: Column(
                children: [
                  for (final d in f.daily)
                    ListTile(
                      dense: true,
                      leading: Icon(
                        weatherIcon(d.$4),
                        color: ApiKind.weather.color,
                      ),
                      title: Text(
                        DateFormat('EEEE, d MMMM', 'uk').format(d.$1),
                      ),
                      trailing: Text(
                        '${fmtTemp(d.$2)} … ${fmtTemp(d.$3)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
