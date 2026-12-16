import 'dart:async';
import 'dart:collection';

import 'api_kind.dart';

/// Sliding-window rate limiter з чергою за пріоритетом.
/// Не більше [maxRequests] запитів за [window]; решта чекає в черзі
/// (спершу high, потім normal, потім low; усередині - FIFO).
/// Після 429 можна поставити паузу [coolDown].
class RateLimiter {
  final int maxRequests;
  final Duration window;
  final void Function(int queued)? onQueueChanged;
  final DateTime Function() _now;

  RateLimiter({
    required this.maxRequests,
    required this.window,
    this.onQueueChanged,
    DateTime Function()? clock,
  }) : _now = clock ?? DateTime.now;

  final Queue<DateTime> _sent = Queue();
  final Map<RequestPriority, Queue<Completer<void>>> _waiting = {
    for (final p in RequestPriority.values) p: Queue(),
  };
  DateTime? _pausedUntil;
  Timer? _timer;

  int get queued => _waiting.values.fold(0, (s, q) => s + q.length);
  bool get isPaused => _pausedUntil != null && _now().isBefore(_pausedUntil!);

  /// Чекає дозволу на запит. true - якщо довелося чекати.
  Future<bool> acquire([
    RequestPriority priority = RequestPriority.normal,
  ]) async {
    _purge();
    if (queued == 0 && !isPaused && _sent.length < maxRequests) {
      _sent.addLast(_now());
      return false;
    }
    final c = Completer<void>();
    _waiting[priority]!.addLast(c);
    onQueueChanged?.call(queued);
    _schedule();
    await c.future;
    return true;
  }

  /// Cool-down після відповіді 429.
  void coolDown(Duration d) {
    final until = _now().add(d);
    if (_pausedUntil == null || until.isAfter(_pausedUntil!)) {
      _pausedUntil = until;
    }
    _schedule();
  }

  void _purge() {
    final border = _now().subtract(window);
    while (_sent.isNotEmpty && !_sent.first.isAfter(border)) {
      _sent.removeFirst();
    }
    if (_pausedUntil != null && !_now().isBefore(_pausedUntil!)) {
      _pausedUntil = null;
    }
  }

  Completer<void>? _nextWaiting() {
    for (final p in RequestPriority.values) {
      if (_waiting[p]!.isNotEmpty) return _waiting[p]!.removeFirst();
    }
    return null;
  }

  void _release() {
    _purge();
    while (queued > 0 && !isPaused && _sent.length < maxRequests) {
      _sent.addLast(_now());
      _nextWaiting()!.complete();
    }
    onQueueChanged?.call(queued);
    if (queued > 0) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    Duration wait;
    if (isPaused) {
      wait = _pausedUntil!.difference(_now());
    } else if (_sent.length >= maxRequests) {
      wait = _sent.first.add(window).difference(_now());
    } else {
      wait = Duration.zero;
    }
    if (wait.isNegative) wait = Duration.zero;
    _timer = Timer(wait + const Duration(milliseconds: 5), _release);
  }

  /// Скільки чекати до наступного вільного слота (для UI).
  Duration get nextSlotIn {
    _purge();
    if (isPaused) return _pausedUntil!.difference(_now());
    if (_sent.length < maxRequests) return Duration.zero;
    final d = _sent.first.add(window).difference(_now());
    return d.isNegative ? Duration.zero : d;
  }

  void dispose() => _timer?.cancel();
}
