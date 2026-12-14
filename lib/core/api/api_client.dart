import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/interceptors/app_build_interceptor.dart';
import 'package:noa/core/api/interceptors/app_check_interceptor.dart';
import 'package:noa/core/api/interceptors/auth_interceptor.dart';
import 'package:noa/core/api/interceptors/connectivity_interceptor.dart';
import 'package:noa/core/api/interceptors/error_interceptor.dart';
import 'package:noa/core/api/interceptors/retry_interceptor.dart';
import 'package:noa/core/api/interceptors/sanitized_dio_logger.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/access_token_refresher.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';

/// Production-grade Dio HTTP client with interceptor pipeline.
///
/// Interceptor order (executed top-to-bottom on request, bottom-to-top on response):
/// 1. [ConnectivityInterceptor] — pre-flight offline check
/// 2. [AuthInterceptor] — JWT attach + 401 refresh
/// 3. [RetryInterceptor] — exponential backoff retry
/// 4. [SanitizedDioLogger] — debug-only: endpoint, payload, status, duration
/// 5. [ErrorInterceptor] — DioException → ApiException normalization
class ApiClient {
  late final Dio _dio;
  late final AccessTokenRefresher accessTokenRefresher;
  final SecureTokenStorage _tokenStorage;

  Dio get dio => _dio;

  ApiClient({
    required SecureTokenStorage tokenStorage,
    required ConnectivityMonitoringService connectivityService,
    AuthExpiredCallback? onAuthExpired,
  }) : _tokenStorage = tokenStorage {
    final baseOptions = BaseOptions(
      baseUrl: NoaEnvConstants.apiBaseUrl,
      connectTimeout: ApiConstants.connectTimeout,
      receiveTimeout: ApiConstants.receiveTimeout,
      sendTimeout: ApiConstants.sendTimeout,
      headers: {
        ApiConstants.contentTypeHeader: ApiConstants.contentTypeJson,
        ApiConstants.acceptHeader: ApiConstants.contentTypeJson,
      },
    );

    _dio = Dio(baseOptions);

    // Bare client for JWT refresh — no auth/queue interceptors (avoids deadlock).
    final refreshDio = Dio(baseOptions);

    accessTokenRefresher = AccessTokenRefresher(
      refreshDio: refreshDio,
      tokenStorage: tokenStorage,
      onAuthExpired: onAuthExpired,
    );

    // Dio 5 runs interceptors in list order for requests, responses and
    // errors. Retry sits before Error: ErrorInterceptor ends the chain with
    // reject(), so anything after it never sees the error.

    _dio.interceptors.addAll([
      // Which build this is (server feature gating for old vs new builds).
      AppBuildInterceptor(),
      ConnectivityInterceptor(connectivityService: connectivityService),
      // Proof of the genuine app (after the offline check, so an offline
      // request fails fast instead of waiting on attestation).
      AppCheckInterceptor(),
      AuthInterceptor(
        tokenStorage: _tokenStorage,
        tokenRefresher: accessTokenRefresher,
        dio: _dio,
      ),
      if (kDebugMode) ..._debugDioLoggers(),
      RetryInterceptor(dio: _dio),
      ErrorInterceptor(),
    ]);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Typed request methods
  // ─────────────────────────────────────────────────────────────────────────

  /// GET request with typed response parsing.
  Future<ApiResponse<T>> get<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        path,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return _parseResponse(response, fromJson);
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  /// POST request with typed response parsing.
  Future<ApiResponse<T>> post<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.post(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return _parseResponse(response, fromJson);
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  /// PUT request with typed response parsing.
  Future<ApiResponse<T>> put<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.put(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return _parseResponse(response, fromJson);
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  /// PATCH request with typed response parsing.
  Future<ApiResponse<T>> patch<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.patch(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return _parseResponse(response, fromJson);
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  /// DELETE request with typed response parsing.
  Future<ApiResponse<T>> delete<T>(
    String path, {
    T Function(Map<String, dynamic>)? fromJson,
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.delete(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
        cancelToken: cancelToken,
      );
      return _parseResponse(response, fromJson);
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Paginated request helper
  // ─────────────────────────────────────────────────────────────────────────

  /// GET request that returns a paginated list.
  ///
  /// Expects paginated REST API response format:
  /// ```json
  /// {"count": 100, "next": "...", "results": [...]}
  /// ```
  Future<ApiResponse<ApiPaginatedResponse<T>>> getPaginated<T>(
    String path, {
    required T Function(Map<String, dynamic>) fromJson,
    Map<String, dynamic>? queryParameters,
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get(
        path,
        queryParameters: queryParameters,
        cancelToken: cancelToken,
      );

      if (response.data is Map<String, dynamic>) {
        final data = response.data as Map<String, dynamic>;
        final results =
            (data['results'] as List?)
                ?.map((e) => fromJson(e as Map<String, dynamic>))
                .toList() ??
            [];
        final total = data['count'] as int? ?? results.length;
        final next = data['next'] as String?;

        return ApiResponse.success(
          ApiPaginatedResponse<T>(
            items: results,
            total: total,
            hasMore: next != null,
            nextCursor: next,
          ),
        );
      }

      return ApiResponse.error(
        ApiException.server(message: 'Invalid paginated response format'),
      );
    } on DioException catch (e) {
      return ApiResponse.error(_extractApiException(e));
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Internal helpers
  // ─────────────────────────────────────────────────────────────────────────

  ApiResponse<T> _parseResponse<T>(
    Response response,
    T Function(Map<String, dynamic>)? fromJson,
  ) {
    if (fromJson == null) {
      // Return raw response data cast to T
      return ApiResponse.success(response.data as T);
    }

    if (response.data == null ||
        response.data == '' ||
        response.statusCode == 204) {
      return ApiResponse.success(fromJson(const {}));
    }

    if (response.data is Map) {
      final map = Map<String, dynamic>.from(
        (response.data as Map).map(
          (key, value) => MapEntry(key.toString(), value),
        ),
      );
      return ApiResponse.success(fromJson(map));
    }

    if (response.data is List) {
      return ApiResponse.success(fromJson({'items': response.data}));
    }

    return ApiResponse.error(
      ApiException.server(message: 'Unexpected response format'),
    );
  }

  ApiException _extractApiException(DioException e) {
    if (e.error is ApiException) {
      return e.error as ApiException;
    }
    return ApiException.unknown(e);
  }

  /// Debug HTTP logging — omitted in profile/release.
  ///
  /// Logs method, endpoint, request payload, status, and duration only
  /// (no response body).
  static List<Interceptor> _debugDioLoggers() {
    return [SanitizedDioLogger(requestPayload: true, error: true)];
  }
}
