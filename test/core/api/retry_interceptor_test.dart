import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/interceptors/error_interceptor.dart';
import 'package:noa/core/api/interceptors/retry_interceptor.dart';

/// Fails the first [failures] calls the way [fail] says, then answers 200.
class _FlakyAdapter implements HttpClientAdapter {
  _FlakyAdapter({required this.failures, required this.fail});

  final int failures;
  final DioException Function(RequestOptions options) fail;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    if (calls <= failures) {
      throw fail(options);
    }
    return ResponseBody.fromString(
      jsonEncode({'ok': true}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// The same order as ApiClient: Retry before Error.
Dio _dio(_FlakyAdapter adapter) {
  final dio = Dio()..httpClientAdapter = adapter;
  dio.interceptors.addAll([
    RetryInterceptor(dio: dio, baseDelay: Duration.zero),
    ErrorInterceptor(),
  ]);
  return dio;
}

DioException _connectionError(RequestOptions o) =>
    DioException.connectionError(requestOptions: o, reason: 'offline');

DioException _receiveTimeout(RequestOptions o) => DioException.receiveTimeout(
  timeout: const Duration(seconds: 30),
  requestOptions: o,
);

void main() {
  const url = 'https://example.test/api/thing/';

  test('a GET that never reached the server is retried and succeeds', () async {
    final adapter = _FlakyAdapter(failures: 2, fail: _connectionError);
    final response = await _dio(adapter).get<dynamic>(url);
    expect(response.statusCode, 200);
    expect(adapter.calls, 3);
  });

  test('a POST is never retried (it may already have run)', () async {
    final adapter = _FlakyAdapter(failures: 1, fail: _connectionError);
    await expectLater(
      _dio(adapter).post<dynamic>(url, data: {'a': 1}),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });

  test('a GET receive timeout is not retried', () async {
    final adapter = _FlakyAdapter(failures: 1, fail: _receiveTimeout);
    await expectLater(
      _dio(adapter).get<dynamic>(url),
      throwsA(isA<DioException>()),
    );
    expect(adapter.calls, 1);
  });

  test('after the last retry the error is still an ApiException', () async {
    final adapter = _FlakyAdapter(failures: 10, fail: _connectionError);
    try {
      await _dio(adapter).get<dynamic>(url);
      fail('expected an error');
    } on DioException catch (e) {
      expect(e.error, isA<ApiException>());
      expect((e.error! as ApiException).type, ApiExceptionType.network);
    }
    // First try plus three retries.
    expect(adapter.calls, 4);
  });
}
