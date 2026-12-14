import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/interceptors/error_interceptor.dart';
import 'package:noa/core/utils/api_user_message.dart';

/// Answers every request with a 413 and [body] as [contentType].
class _TooLargeAdapter implements HttpClientAdapter {
  _TooLargeAdapter(this.body, this.contentType);

  final String body;
  final String contentType;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      413,
      headers: {
        Headers.contentTypeHeader: [contentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Future<ApiException> _errorFor(String body, String contentType) async {
  final dio = Dio()
    ..httpClientAdapter = _TooLargeAdapter(body, contentType)
    ..interceptors.add(ErrorInterceptor());
  try {
    await dio.post<dynamic>('https://example.test/execute/');
  } on DioException catch (e) {
    return e.error! as ApiException;
  }
  fail('expected a 413');
}

void main() {
  test('the ingress HTML 413 becomes request_too_large', () async {
    final error = await _errorFor(
      '<html><head><title>413 Request Entity Too Large</title></head></html>',
      'text/html',
    );
    expect(error.statusCode, 413);
    expect(error.errorCode, 'request_too_large');
    expect(error.message, isNot(contains('<html>')));
  });

  test('the API JSON 413 has no field errors to show', () async {
    final error = await _errorFor(
      jsonEncode({
        'errorCode': 'request_too_large',
        'message': 'Request body is too large.',
        'details': {'maxBytes': 4194304},
      }),
      Headers.jsonContentType,
    );
    expect(error.statusCode, 413);
    expect(error.errorCode, 'request_too_large');
    expect(error.errors, isNull);
  });

  test(
    'outside mini-apps a 413 reads as too large, not a form error',
    () async {
      final error = await _errorFor(
        jsonEncode({
          'errorCode': 'request_too_large',
          'message': 'Request body is too large.',
          'details': {'maxBytes': 4194304},
        }),
        Headers.jsonContentType,
      );
      expect(
        userFacingApiMessage(error),
        'That is too large to send. Try a smaller photo or file.',
      );
    },
  );
}
