import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../core/api_keys.dart';
import '../core/api_kind.dart';

/// Відповідь демо-сервера.
class MockResponse {
  final int status;
  final Object? body;
  final Map<String, String> headers;
  const MockResponse(this.status, this.body, [this.headers = const {}]);
}

/// Базовий демо-сервер у вигляді HttpClientAdapter для dio.
/// Імітує затримку мережі і режими збою (500, таймаут, 429).
abstract class MockServer implements HttpClientAdapter {
  final ApiKind api;
  final ApiKeyStore keys;
  final Random rnd;
  final Duration minLatency;
  final Duration maxLatency;
  MockServer(
    this.api,
    this.keys, {
    int seed = 7,
    this.minLatency = const Duration(milliseconds: 250),
    this.maxLatency = const Duration(milliseconds: 700),
  }) : rnd = Random(seed);

  MockResponse handle(RequestOptions o);

  @override
  Future<ResponseBody> fetch(
    RequestOptions o,
    Stream<Uint8List>? body,
    Future<void>? cancel,
  ) async {
    final ms =
        minLatency.inMilliseconds +
        rnd.nextInt(
          max(1, maxLatency.inMilliseconds - minLatency.inMilliseconds),
        );
    final mode = keys.mockModes[api] ?? MockMode.ok;
    if (mode == MockMode.timeout) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionTimeout,
        message: 'demo timeout',
      );
    }
    await Future<void>.delayed(Duration(milliseconds: ms));
    final r = switch (mode) {
      MockMode.serverError => const MockResponse(503, {
        'message': 'Service Unavailable (demo)',
      }),
      MockMode.rateLimit => const MockResponse(
        429,
        {'message': 'Too Many Requests (demo)'},
        {'retry-after': '3'},
      ),
      _ => handle(o),
    };
    return ResponseBody.fromString(
      jsonEncode(r.body),
      r.status,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        for (final e in r.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
