import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api_error.dart';
import '../core/api_kind.dart';
import '../state/aggregator_provider.dart';

String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 60) return 'щойно';
  if (d.inMinutes < 60) return '${d.inMinutes} хв тому';
  if (d.inHours < 24) return '${d.inHours} год тому';
  return DateFormat('dd.MM HH:mm').format(t);
}

/// OWM icon code -> Material icon.
IconData weatherIcon(String code) => switch (code.substring(0, 2)) {
  '01' => Icons.wb_sunny_outlined,
  '02' => Icons.wb_cloudy_outlined,
  '03' || '04' => Icons.cloud_outlined,
  '09' || '10' => Icons.umbrella_outlined,
  '11' => Icons.thunderstorm_outlined,
  '13' => Icons.ac_unit,
  '50' => Icons.foggy,
  _ => Icons.cloud_outlined,
};

String fmtTemp(double t) => '${t.round() > 0 ? '+' : ''}${t.round()}°';

/// Заголовок секції з її власним станом: завантаження, помилка, кеш.
class SectionStatus extends StatelessWidget {
  final ApiKind api;
  final Section section;
  final VoidCallback onRetry;
  final String? title;
  const SectionStatus({
    super.key,
    required this.api,
    required this.section,
    required this.onRetry,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final e = section.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(api.icon, color: api.color, size: 20),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                title ?? '${api.label} · ${api.provider}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            if (section.loading)
              const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else if (section.updatedAt != null)
              Text(
                section.fromCache
                    ? 'кеш · ${ago(section.updatedAt!)}'
                    : ago(section.updatedAt!),
                style: TextStyle(
                  fontSize: 11,
                  color: section.fromCache
                      ? Colors.orange.shade800
                      : Colors.grey,
                ),
              ),
          ],
        ),
        if (e != null) ...[
          const SizedBox(height: 6),
          ErrorBanner(
            error: e,
            fromCache: section.fromCache && section.hasData,
            onRetry: onRetry,
          ),
        ],
      ],
    );
  }
}

class ErrorBanner extends StatelessWidget {
  final ApiError error;
  final bool fromCache;
  final VoidCallback onRetry;
  const ErrorBanner({
    super.key,
    required this.error,
    required this.onRetry,
    this.fromCache = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = fromCache ? Colors.orange : Colors.red;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(
        color: color.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(
            fromCache ? Icons.history : Icons.error_outline,
            size: 18,
            color: color.shade800,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              fromCache
                  ? '${error.message}. Показано збережені дані.'
                  : error.message,
              style: TextStyle(fontSize: 12, color: color.shade900),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Повторити')),
        ],
      ),
    );
  }
}

class DemoBanner extends StatelessWidget {
  final String text;
  const DemoBanner(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: Colors.amber.shade100,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 12),
    ),
  );
}

/// Мініграфік (sparkline) для акцій.
class Sparkline extends StatelessWidget {
  final List<double> values;
  final Color color;
  const Sparkline(this.values, {super.key, required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SparkPainter(values, color), size: Size.infinite);
}

class _SparkPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  _SparkPainter(this.v, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce((a, b) => a < b ? a : b);
    final hi = v.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo).abs() < 1e-9 ? 1 : hi - lo;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = i / (v.length - 1) * size.width;
      final y = size.height - (v[i] - lo) / span * size.height;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: .12));
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.v != v || old.color != color;
}
