import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';

const _timeStampKey = '_sdl_timeStamp_';

/// Debug-only Dio logger: method, endpoint, request payload, status, duration.
///
/// Does **not** print response bodies (avoids huge `/users/me/` dumps).
class SanitizedDioLogger extends Interceptor {
  SanitizedDioLogger({this.requestPayload = true, this.error = true});

  /// When true, logs a sanitized request payload (never response body).
  final bool requestPayload;

  final bool error;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (kDebugMode) {
      options.extra[_timeStampKey] =
          DateTime.timestamp().millisecondsSinceEpoch;
      debugPrint('[API] → ${options.method} ${_endpoint(options)}');
      if (requestPayload) {
        _printPayload(options);
      }
    }

    handler.next(options);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    if (kDebugMode) {
      final options = response.requestOptions;
      final elapsedMs = _elapsedMs(options);
      final statusCode = response.statusCode ?? 0;
      final ok = statusCode >= 200 && statusCode < 300;

      debugPrint(
        '[API] ← ${options.method} ${_endpoint(options)} '
        '${ok ? 'OK' : 'FAIL'} $statusCode · ${elapsedMs}ms',
      );
    }

    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode && error) {
      final options = err.requestOptions;
      final elapsedMs = _elapsedMs(options);
      final statusCode = err.response?.statusCode;
      final statusLabel = statusCode != null ? '$statusCode' : err.type.name;

      debugPrint(
        '[API] ← ${options.method} ${_endpoint(options)} '
        'FAIL $statusLabel · ${elapsedMs}ms',
      );
    }

    handler.next(err);
  }

  int _elapsedMs(RequestOptions options) {
    final started = options.extra[_timeStampKey];
    if (started is! int) {
      return 0;
    }
    return DateTime.timestamp().millisecondsSinceEpoch - started;
  }

  /// Path + query only (no scheme/host noise when baseUrl is known).
  String _endpoint(RequestOptions options) {
    final path = options.uri.path;
    final query = options.uri.hasQuery ? '?${options.uri.query}' : '';
    return '$path$query';
  }

  void _printPayload(RequestOptions options) {
    final data = options.data;
    if (data == null) {
      if (options.queryParameters.isNotEmpty) {
        debugPrint('[API]   payload: ${_compactJson(options.queryParameters)}');
      }
      return;
    }

    debugPrint('[API]   payload: ${_compactJson(data)}');
  }

  String _compactJson(Object? data) {
    if (data is FormData) {
      final fields = <String, dynamic>{
        for (final e in data.fields) e.key: e.value,
        for (final e in data.files) e.key: '[file:${e.value.filename}]',
      };
      return _compactJson(fields);
    }

    if (data is Map || data is List) {
      final sanitized = LogPayloadSanitizer.sanitize(data);
      return LogPayloadSanitizer.truncateText(
        jsonEncode(sanitized),
        maxTotal: ApiConstants.apiDebugMaxJsonChars,
      );
    }

    if (data is String) {
      return LogPayloadSanitizer.truncateText(
        data,
        maxTotal: ApiConstants.apiDebugMaxJsonChars,
      );
    }

    return LogPayloadSanitizer.truncateText(
      data.toString(),
      maxTotal: ApiConstants.apiDebugMaxJsonChars,
    );
  }
}
