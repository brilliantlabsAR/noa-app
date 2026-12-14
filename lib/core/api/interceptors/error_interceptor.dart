import 'dart:io';

import 'package:dio/dio.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/api_error_codes.dart';

/// Normalizes all Dio errors into [ApiException].
///
/// Parses API error response bodies (`{"detail": "...", "code": "..."}`)
/// and maps [DioExceptionType] to [ApiExceptionType].
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    // A failed retry comes back already mapped by the retried request's own
    // chain; mapping it again would lose that message.
    final existing = err.error;
    final apiException = existing is ApiException
        ? existing
        : _mapToApiException(err);

    handler.reject(
      DioException(
        requestOptions: err.requestOptions,
        response: err.response,
        type: err.type,
        error: apiException,
      ),
    );
  }

  ApiException _mapToApiException(DioException err) {
    // Handle based on DioExceptionType first
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return ApiException.timeout(
          'Request to ${err.requestOptions.path} timed out',
        );

      case DioExceptionType.connectionError:
        return _handleConnectionError(err);

      case DioExceptionType.cancel:
        return ApiException.cancelled();

      case DioExceptionType.badResponse:
        return _handleBadResponse(err);

      case DioExceptionType.badCertificate:
        return ApiException(
          type: ApiExceptionType.network,
          message: 'SSL certificate error — connection not secure',
          originalError: err,
        );

      case DioExceptionType.unknown:
        return _handleUnknownError(err);
    }
  }

  ApiException _handleConnectionError(DioException err) {
    final error = err.error;
    if (error is SocketException) {
      // DNS failure
      if (error.osError?.errorCode == 8) {
        return ApiException.network(
          'DNS lookup failed — check your connection',
        );
      }
      // Connection refused
      if (error.osError?.errorCode == 61 || error.osError?.errorCode == 111) {
        return ApiException.network('Server unreachable — connection refused');
      }
      return ApiException.network('Network error: ${error.message}');
    }
    return ApiException.network('Unable to connect to server');
  }

  ApiException _handleBadResponse(DioException err) {
    final statusCode = err.response?.statusCode ?? 0;
    final data = err.response?.data;

    // Try to parse API error body
    String? detail;
    String? code;
    Map<String, dynamic>? fieldErrors;

    if (data is Map<String, dynamic>) {
      detail =
          data['detail']?.toString() ??
          data['message']?.toString() ??
          data['error']?.toString();
      code = data['errorCode']?.toString() ?? data['code']?.toString();

      final details = data['details'];
      if (details is Map<String, dynamic> && details.isNotEmpty) {
        fieldErrors = Map<String, dynamic>.from(details);
      } else if (detail == null && data.isNotEmpty) {
        // Field-level validation errors: {"field": ["error1", "error2"]}
        fieldErrors = <String, dynamic>{};
        data.forEach((key, value) {
          if (key != 'detail' &&
              key != 'code' &&
              key != 'errorCode' &&
              key != 'error' &&
              key != 'message' &&
              key != 'success' &&
              key != 'details') {
            fieldErrors![key] = value;
          }
        });
        if (fieldErrors.isEmpty) {
          fieldErrors = null;
        }
      }
    } else if (data is String && data.isNotEmpty) {
      detail = data;
    }

    final message = detail ?? 'Request failed';

    switch (statusCode) {
      case 400:
        return ApiException.validation(
          message: message,
          errors: fieldErrors,
          statusCode: 400,
          errorCode: code,
        );
      case 401:
        return ApiException(
          type: ApiExceptionType.auth,
          message: message,
          statusCode: 401,
          errorCode: code,
        );
      case 402:
        return ApiException(
          type: ApiExceptionType.forbidden,
          message: message,
          statusCode: 402,
          errorCode: code ?? 'quota_exceeded',
        );
      case 403:
        return ApiException(
          type: ApiExceptionType.forbidden,
          message: message,
          statusCode: 403,
          errorCode: code,
        );
      case 404:
        return ApiException(
          type: ApiExceptionType.notFound,
          message: message,
          statusCode: 404,
          errorCode: code,
        );
      case 413:
        // The ingress answers with an HTML page and the API with
        // `request_too_large` JSON; neither body is user-facing text, and
        // its `details` (`maxBytes`) are not field errors.
        return const ApiException(
          type: ApiExceptionType.validation,
          message: 'Request too large',
          statusCode: 413,
          errorCode: ApiErrorCodes.requestTooLarge,
        );
      case 422:
        return ApiException.validation(
          message: message,
          errors: fieldErrors,
          statusCode: 422,
          errorCode: code ?? 'validation_error',
        );
      case 429:
        // The server's own code and fields (e.g. `rate_limited` +
        // `retry_after`) stay readable in [ApiException.errors].
        return ApiException(
          type: ApiExceptionType.server,
          message: 'Too many requests — please slow down',
          statusCode: 429,
          errorCode: 'too_many_requests',
          errors: data is Map<String, dynamic>
              ? Map<String, dynamic>.from(data)
              : null,
        );
      default:
        if (statusCode >= 500) {
          return ApiException(
            type: ApiExceptionType.server,
            message: message,
            statusCode: statusCode,
            errorCode: code,
            errors: fieldErrors,
          );
        }
        return ApiException(
          type: ApiExceptionType.unknown,
          message: message,
          statusCode: statusCode,
          errorCode: code,
          errors: fieldErrors,
          originalError: err,
        );
    }
  }

  ApiException _handleUnknownError(DioException err) {
    final error = err.error;

    if (error is SocketException) {
      return ApiException.network(error.message);
    }
    if (error is FormatException) {
      return ApiException(
        type: ApiExceptionType.server,
        message: 'Invalid response from server',
        originalError: error,
      );
    }
    if (error is ApiException) {
      return error;
    }

    return ApiException.unknown(error);
  }
}
