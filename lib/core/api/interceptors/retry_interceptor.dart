import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:noa/core/api/api_constants.dart';

/// Retries failed requests with exponential backoff.
///
/// Retries on:
/// - [SocketException] (network errors)
/// - [TimeoutException] (request timeouts)
/// - Server errors: 500, 502, 503, 504
///
/// Does NOT retry:
/// - Client errors: 400, 401, 403, 404, 422
/// - Cancelled requests
///
/// Respects the `Retry-After` header if present.
class RetryInterceptor extends Interceptor {
  final Dio _dio;
  final int maxRetries;
  final Duration baseDelay;

  RetryInterceptor({
    required Dio dio,
    this.maxRetries = ApiConstants.maxRetries,
    this.baseDelay = const Duration(seconds: 1),
  }) : _dio = dio;

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final attempt = _getAttempt(err.requestOptions);

    // Don't retry if max attempts reached
    if (attempt >= maxRetries) {
      handler.next(err);
      return;
    }

    // Don't retry if not retryable
    if (!_shouldRetry(err)) {
      handler.next(err);
      return;
    }

    final nextAttempt = attempt + 1;
    final delay = _getDelay(err, nextAttempt);

    await Future.delayed(delay);

    try {
      // Mark the attempt count on the request
      err.requestOptions.extra['_retry_attempt'] = nextAttempt;

      final response = await _dio.fetch(err.requestOptions);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  /// Reads only. A POST may already have run on the server (a mini-app step
  /// is billed and logged per call), so sending it again could run it twice.
  static const Set<String> _repeatableMethods = {'GET', 'HEAD'};

  /// Determine if the error is retryable.
  bool _shouldRetry(DioException err) {
    if (!_repeatableMethods.contains(err.requestOptions.method.toUpperCase())) {
      return false;
    }

    // Never retry cancelled requests
    if (err.type == DioExceptionType.cancel) {
      return false;
    }

    // Retry when the request never reached the server. A receive timeout is
    // not retried: a slow server stays slow, and three more waits would hold
    // a screen for about two minutes.
    if (err.type == DioExceptionType.connectionError ||
        err.type == DioExceptionType.connectionTimeout ||
        err.type == DioExceptionType.sendTimeout) {
      return true;
    }

    // Retry on SocketException
    if (err.error is SocketException) {
      return true;
    }

    // Retry on server errors
    final statusCode = err.response?.statusCode;
    if (statusCode != null &&
        ApiConstants.retryableStatusCodes.contains(statusCode)) {
      return true;
    }

    // Don't retry client errors
    if (statusCode != null &&
        ApiConstants.nonRetryableStatusCodes.contains(statusCode)) {
      return false;
    }

    return false;
  }

  /// Calculate delay using exponential backoff, respecting Retry-After header.
  Duration _getDelay(DioException err, int attempt) {
    // Check Retry-After header
    final retryAfter = err.response?.headers.value(
      ApiConstants.retryAfterHeader,
    );
    if (retryAfter != null) {
      final seconds = int.tryParse(retryAfter);
      if (seconds != null && seconds > 0) {
        return Duration(seconds: seconds);
      }
    }

    // Exponential backoff: 1s, 2s, 4s
    final delayMs = baseDelay.inMilliseconds * (1 << (attempt - 1));
    return Duration(milliseconds: delayMs);
  }

  int _getAttempt(RequestOptions options) {
    return (options.extra['_retry_attempt'] as int?) ?? 0;
  }
}
