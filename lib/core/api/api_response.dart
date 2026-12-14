/// API response wrappers and exception types.
///
/// Every API call returns an [ApiResponse] which is either a success with data
/// or an error with a typed [ApiException]. This provides consistent error
/// handling across the entire app without try/catch boilerplate.
library;

/// The type of API error that occurred.
enum ApiExceptionType {
  /// No network connection available.
  network,

  /// Request timed out.
  timeout,

  /// Server returned an error (5xx).
  server,

  /// Authentication failed or token expired (401).
  auth,

  /// Validation error (422) or bad request (400).
  validation,

  /// Request was forbidden (403).
  forbidden,

  /// Resource not found (404).
  notFound,

  /// Request was cancelled.
  cancelled,

  /// Unclassified error.
  unknown,
}

/// Structured API exception with type, message, and optional details.
class ApiException implements Exception {
  final ApiExceptionType type;
  final String message;
  final int? statusCode;
  final String? errorCode;
  final Map<String, dynamic>? errors;
  final Object? originalError;

  const ApiException({
    required this.type,
    required this.message,
    this.statusCode,
    this.errorCode,
    this.errors,
    this.originalError,
  });

  factory ApiException.network([String? message]) => ApiException(
    type: ApiExceptionType.network,
    message: message ?? 'No internet connection',
  );

  factory ApiException.timeout([String? message]) => ApiException(
    type: ApiExceptionType.timeout,
    message: message ?? 'Request timed out',
  );

  factory ApiException.server({String? message, int? statusCode}) =>
      ApiException(
        type: ApiExceptionType.server,
        message: message ?? 'Server error',
        statusCode: statusCode,
      );

  factory ApiException.auth([String? message]) => ApiException(
    type: ApiExceptionType.auth,
    message: message ?? 'Authentication failed',
    statusCode: 401,
  );

  factory ApiException.validation({
    String? message,
    Map<String, dynamic>? errors,
    int? statusCode,
    String? errorCode,
  }) => ApiException(
    type: ApiExceptionType.validation,
    message: message ?? 'Validation error',
    statusCode: statusCode ?? 422,
    errorCode: errorCode,
    errors: errors,
  );

  factory ApiException.forbidden([String? message]) => ApiException(
    type: ApiExceptionType.forbidden,
    message: message ?? 'Access denied',
    statusCode: 403,
  );

  factory ApiException.notFound([String? message]) => ApiException(
    type: ApiExceptionType.notFound,
    message: message ?? 'Resource not found',
    statusCode: 404,
  );

  factory ApiException.cancelled([String? message]) => ApiException(
    type: ApiExceptionType.cancelled,
    message: message ?? 'Request cancelled',
  );

  factory ApiException.unknown([Object? error]) => ApiException(
    type: ApiExceptionType.unknown,
    message: error?.toString() ?? 'An unexpected error occurred',
    originalError: error,
  );

  bool get isNetworkError => type == ApiExceptionType.network;
  bool get isAuthError => type == ApiExceptionType.auth;
  bool get isServerError => type == ApiExceptionType.server;
  bool get isValidationError => type == ApiExceptionType.validation;

  @override
  String toString() {
    final status = statusCode != null ? ' [$statusCode]' : '';
    return 'ApiException.${type.name}$status: $message';
  }
}

/// Sealed result type for API calls.
///
/// Usage:
/// ```dart
/// final result = await apiClient.get<User>('/user/me', fromJson: User.fromJson);
/// switch (result) {
///   case ApiSuccess(:final data):
///     // use data
///   case ApiError(:final exception):
///     // handle error
/// }
/// ```
sealed class ApiResponse<T> {
  const ApiResponse();

  factory ApiResponse.success(T data) = ApiSuccess<T>;
  factory ApiResponse.error(ApiException exception) = ApiError<T>;

  /// Convenience: returns data or throws.
  T get dataOrThrow {
    return switch (this) {
      ApiSuccess(:final data) => data,
      ApiError(:final exception) => throw exception,
    };
  }

  /// Convenience: returns data or null.
  T? get dataOrNull {
    return switch (this) {
      ApiSuccess(:final data) => data,
      ApiError() => null,
    };
  }

  /// Map success data to a new type.
  ApiResponse<R> map<R>(R Function(T data) transform) {
    return switch (this) {
      ApiSuccess(:final data) => ApiResponse.success(transform(data)),
      ApiError(:final exception) => ApiResponse.error(exception),
    };
  }
}

class ApiSuccess<T> extends ApiResponse<T> {
  final T data;
  const ApiSuccess(this.data);
}

class ApiError<T> extends ApiResponse<T> {
  final ApiException exception;
  const ApiError(this.exception);
}

/// Paginated API response for list endpoints.
class ApiPaginatedResponse<T> {
  final List<T> items;
  final int total;
  final int? page;
  final int? pageSize;
  final String? nextCursor;
  final bool hasMore;

  const ApiPaginatedResponse({
    required this.items,
    required this.total,
    this.page,
    this.pageSize,
    this.nextCursor,
    required this.hasMore,
  });
}
