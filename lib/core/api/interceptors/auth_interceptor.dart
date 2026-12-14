import 'package:dio/dio.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/access_token_refresher.dart';

/// Attaches JWT Bearer token to every request and handles 401 refresh.
///
/// Flow:
/// 1. On request: reads access token from [SecureTokenStorage] → attaches header
/// 2. On 401: single-flight refresh via [AccessTokenRefresher] (bare Dio) →
///    retries the original request with the new access token
/// 3. On refresh failure: emits auth expiry callback (via refresher)
///
/// Uses a plain [Interceptor] (not [QueuedInterceptor]) so `await` retry on the
/// app Dio cannot deadlock the interceptor queue. Concurrent 401s coalesce on
/// [AccessTokenRefresher.isRefreshing] / [AccessTokenRefresher.waitForRefresh].
///
/// Skips auth header for endpoints listed in [ApiConstants.publicEndpoints].
class AuthInterceptor extends Interceptor {
  final SecureTokenStorage _tokenStorage;
  final AccessTokenRefresher _tokenRefresher;
  final Dio _dio;

  AuthInterceptor({
    required SecureTokenStorage tokenStorage,
    required AccessTokenRefresher tokenRefresher,
    required Dio dio,
  }) : _tokenStorage = tokenStorage,
       _tokenRefresher = tokenRefresher,
       _dio = dio;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    // Skip auth for public endpoints
    final path = options.path;
    if (ApiConstants.publicEndpoints.any((ep) => path.contains(ep))) {
      handler.next(options);
      return;
    }
    if (options.extra[ApiConstants.callerOwnsAuthExtra] == true) {
      handler.next(options);
      return;
    }
    // The JWT goes only to the API's own origin, never to an absolute URL
    // on another host passed to this Dio.
    if (!isApiOrigin(options)) {
      handler.next(options);
      return;
    }

    // If a refresh is in progress, wait for it to complete
    if (_tokenRefresher.isRefreshing) {
      final newToken = await _tokenRefresher.waitForRefresh();
      if (newToken != null) {
        options.headers[ApiConstants.authorizationHeader] =
            '${ApiConstants.bearerPrefix}$newToken';
      }
      handler.next(options);
      return;
    }

    // Attach current token
    final token = await _tokenStorage.getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers[ApiConstants.authorizationHeader] =
          '${ApiConstants.bearerPrefix}$token';
    }

    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    // Only handle 401 Unauthorized
    if (err.response?.statusCode != 401) {
      handler.next(err);
      return;
    }

    final path = err.requestOptions.path;

    if (err.requestOptions.extra[ApiConstants.callerOwnsAuthExtra] == true) {
      handler.next(err);
      return;
    }

    // A 401 from another host is not our session: no refresh, no retry
    // with our token.
    if (!isApiOrigin(err.requestOptions)) {
      handler.next(err);
      return;
    }

    // Login/register/OTP failures are not session expiry — surface 401 to UI.
    if (_isPublicAuthPath(path)) {
      handler.next(err);
      return;
    }

    // Suspended account: the 401 says so (a refresh would only report a
    // replaced session). Log out with the suspension message, no refresh.
    if (AccessTokenRefresher.isAccountSuspendedError(err)) {
      _tokenRefresher.expireSession(suspended: true);
      handler.next(err);
      return;
    }

    // Don't try to refresh if we're already on the refresh endpoint
    if (path.contains(ApiConstants.refreshEndpoint)) {
      handler.next(err);
      return;
    }

    // If already refreshing, wait for the in-flight refresh
    if (_tokenRefresher.isRefreshing) {
      final newToken = await _tokenRefresher.waitForRefresh();
      if (newToken != null) {
        final retryResponse = await _retryRequest(err.requestOptions, newToken);
        if (retryResponse != null) {
          handler.resolve(retryResponse);
          return;
        }
      }
      handler.next(err);
      return;
    }

    final newToken = await _tokenRefresher.refreshAccessToken();
    if (newToken != null) {
      final retryResponse = await _retryRequest(err.requestOptions, newToken);
      if (retryResponse != null) {
        handler.resolve(retryResponse);
        return;
      }
    }

    handler.next(err);
  }

  /// Retry the original request with a new access token.
  Future<Response?> _retryRequest(
    RequestOptions options,
    String newToken,
  ) async {
    try {
      options.headers[ApiConstants.authorizationHeader] =
          '${ApiConstants.bearerPrefix}$newToken';
      final response = await _dio.fetch(options);
      return response;
    } catch (e) {
      return null;
    }
  }

  /// Whether [options] targets the same scheme, host and port as its
  /// `baseUrl`. False when there is no base URL.
  static bool isApiOrigin(RequestOptions options) {
    final base = Uri.tryParse(options.baseUrl);
    if (base == null || base.host.isEmpty) {
      return false;
    }
    final target = options.uri;
    return target.scheme == base.scheme &&
        target.host == base.host &&
        target.port == base.port;
  }

  bool _isPublicAuthPath(String path) {
    return ApiConstants.publicEndpoints.any((ep) => path.contains(ep));
  }
}
