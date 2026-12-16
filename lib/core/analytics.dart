import 'package:flutter/foundation.dart';

import 'api_kind.dart';

/// Статистика одного API.
class ApiStats {
  int requests = 0;
  int success = 0;
  int errors = 0;
  int retries = 0;
  int rateLimitWaits = 0;
  int cacheFallbacks = 0;
  int tokenRefreshes = 0;
  int totalLatencyMs = 0;
  int queued = 0;
  String? lastError;

  double get avgLatency =>
      success + errors == 0 ? 0 : totalLatencyMs / (success + errors);
  double get successRate => requests == 0 ? 0 : success / requests * 100;
}

/// Запис журналу запитів.
class RequestLog {
  final DateTime at;
  final ApiKind api;
  final String method;
  final String path;
  final int? status;
  final int ms;
  final String? error;
  const RequestLog(
    this.at,
    this.api,
    this.method,
    this.path,
    this.status,
    this.ms,
    this.error,
  );
}

/// Analytics per API: оновлюється інтерсепторами, показується на екрані.
class ApiAnalytics extends ChangeNotifier {
  ApiAnalytics._();
  static final instance = ApiAnalytics._();

  final Map<ApiKind, ApiStats> stats = {
    for (final k in ApiKind.values) k: ApiStats(),
  };
  final List<RequestLog> log = [];

  void _changed() => notifyListeners();

  void request(ApiKind k) {
    stats[k]!.requests++;
    _changed();
  }

  void response(ApiKind k, RequestLog entry, {required bool ok}) {
    final s = stats[k]!;
    if (ok) {
      s.success++;
    } else {
      s.errors++;
      s.lastError = entry.error;
    }
    s.totalLatencyMs += entry.ms;
    log.insert(0, entry);
    if (log.length > 100) log.removeLast();
    _changed();
  }

  void retry(ApiKind k) {
    stats[k]!.retries++;
    _changed();
  }

  void rateLimitWait(ApiKind k) {
    stats[k]!.rateLimitWaits++;
    _changed();
  }

  void queueSize(ApiKind k, int n) {
    stats[k]!.queued = n;
    _changed();
  }

  void cacheFallback(ApiKind k) {
    stats[k]!.cacheFallbacks++;
    _changed();
  }

  void tokenRefresh() {
    stats[ApiKind.backend]!.tokenRefreshes++;
    _changed();
  }

  void reset() {
    for (final k in ApiKind.values) {
      stats[k] = ApiStats();
    }
    log.clear();
    _changed();
  }
}
