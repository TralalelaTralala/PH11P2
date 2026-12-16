import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/api_kind.dart';
import '../models/models.dart';
import '../state/aggregator_provider.dart';
import '../widgets/common.dart';

/// News feed з різних джерел: категорії (паралельні запити) + фільтр джерела.
class NewsScreen extends StatefulWidget {
  const NewsScreen({super.key});

  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  String? _source;

  @override
  Widget build(BuildContext context) {
    final a = context.watch<AggregatorProvider>();
    final all = a.news.data ?? const <Article>[];
    final sources = {for (final n in all) n.sourceId: n.sourceName};
    final shown = _source == null
        ? all
        : all.where((n) => n.sourceId == _source).toList();

    return RefreshIndicator(
      onRefresh: a.loadNews,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final e in AggregatorProvider.allCategories.entries)
                FilterChip(
                  label: Text(e.value),
                  selected: a.categories.contains(e.key),
                  onSelected: (_) => a.toggleCategory(e.key),
                ),
            ],
          ),
          const SizedBox(height: 6),
          SectionStatus(
            api: ApiKind.news,
            section: a.news,
            onRetry: a.loadNews,
            title:
                'NewsAPI · ${a.categories.length} категорії · ${sources.length} джерел',
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('Усі джерела'),
                    selected: _source == null,
                    onSelected: (_) => setState(() => _source = null),
                  ),
                ),
                for (final s in sources.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(s.value),
                      selected: _source == s.key,
                      onSelected: (v) =>
                          setState(() => _source = v ? s.key : null),
                    ),
                  ),
              ],
            ),
          ),
          for (final n in shown)
            Card(
              child: ListTile(
                title: Text(
                  n.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '${n.sourceName} · ${AggregatorProvider.allCategories[n.category] ?? n.category} · ${ago(n.publishedAt.toLocal())}',
                    style: TextStyle(color: ApiKind.news.color),
                  ),
                ),
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (_) => Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n.title,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(n.description),
                        const SizedBox(height: 8),
                        Text(
                          n.url,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
