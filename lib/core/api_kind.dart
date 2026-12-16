import 'package:flutter/material.dart';

/// Зовнішні API, які обʼєднує застосунок, + власний бекенд (JWT).
enum ApiKind {
  weather('Погода', 'OpenWeatherMap', Icons.cloud_outlined, Color(0xFF1E88E5)),
  news('Новини', 'NewsAPI', Icons.newspaper, Color(0xFF8E24AA)),
  stocks('Акції', 'Alpha Vantage', Icons.show_chart, Color(0xFF2E7D32)),
  backend(
    'Бекенд',
    'Aggregator API (JWT)',
    Icons.dns_outlined,
    Color(0xFF6D4C41),
  );

  final String label;
  final String provider;
  final IconData icon;
  final Color color;
  const ApiKind(this.label, this.provider, this.icon, this.color);
}

/// Пріоритет запиту для черги rate limiter.
enum RequestPriority { high, normal, low }
