/// Centralized API configuration constants.
///
/// All timeout, retry, and header values used by the Dio client and its
/// interceptors are defined here to keep configuration in one place.
class ApiConstants {
  ApiConstants._();

  // ─────────────────────────────────────────────────────────────────────────
  // Timeouts
  // ─────────────────────────────────────────────────────────────────────────

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 15);

  // ─────────────────────────────────────────────────────────────────────────
  // Retry
  // ─────────────────────────────────────────────────────────────────────────

  static const int maxRetries = 3;
  static const Duration retryBaseDelay = Duration(seconds: 1);

  /// HTTP status codes that trigger a retry.
  static const Set<int> retryableStatusCodes = {500, 502, 503, 504};

  /// HTTP status codes that should NOT be retried (client errors).
  static const Set<int> nonRetryableStatusCodes = {400, 401, 403, 404, 422};

  // ─────────────────────────────────────────────────────────────────────────
  // Headers
  // ─────────────────────────────────────────────────────────────────────────

  static const String authorizationHeader = 'Authorization';
  static const String bearerPrefix = 'Bearer ';
  static const String contentTypeHeader = 'Content-Type';
  static const String contentTypeJson = 'application/json';
  static const String acceptHeader = 'Accept';
  static const String retryAfterHeader = 'Retry-After';

  // ─────────────────────────────────────────────────────────────────────────
  // Debug logging (FCM — [FcmDebugLogger]; HTTP — [SanitizedDioLogger] in debug builds)
  // ─────────────────────────────────────────────────────────────────────────

  /// Max characters for pretty-printed FCM JSON in the debug console.
  static const int apiDebugMaxJsonChars = 12000;

  // ─────────────────────────────────────────────────────────────────────────
  // Auth endpoints (excluded from auth interceptor)
  // ─────────────────────────────────────────────────────────────────────────

  /// Paths that should NOT have an Authorization header attached.
  static const Set<String> publicEndpoints = {
    '/api/auth/login/email',
    '/api/auth/otp/verify',
    '/api/auth/login/google',
    '/api/auth/login/apple',
    '/api/auth/token/refresh',
    '/api/auth/token/verify',
    '/api/v1/app/version-check',
  };

  /// Request `extra` flag: the caller set its own Authorization header (e.g.
  /// logout using the old account's snapshotted token). The auth interceptor
  /// must neither replace it nor run the shared 401 refresh — that path clears
  /// whatever session is stored now and may force-logout the next account.
  static const String callerOwnsAuthExtra = 'callerOwnsAuth';

  /// The token refresh endpoint path.
  static const String refreshEndpoint = '/api/auth/token/refresh/';

  /// Refresh access token this long before [SecureTokenStorage] expiry.
  static const Duration accessTokenRefreshMargin = Duration(minutes: 5);

  // ─────────────────────────────────────────────────────────────────────────
  // Request queue
  // ─────────────────────────────────────────────────────────────────────────

  static const int maxQueueSize = 100;
  static const Duration queueItemTtl = Duration(hours: 24);

  // ─────────────────────────────────────────────────────────────────────────
  // Helpers
  // ─────────────────────────────────────────────────────────────────────────

  /// Whether the given status code indicates a successful response.
  static bool isSuccessful(int statusCode) {
    return statusCode >= 200 && statusCode < 300;
  }

  /// Whether the given status code is a client error.
  static bool isClientError(int statusCode) {
    return statusCode >= 400 && statusCode < 500;
  }

  /// Whether the given status code is a server error.
  static bool isServerError(int statusCode) {
    return statusCode >= 500 && statusCode < 600;
  }
}
