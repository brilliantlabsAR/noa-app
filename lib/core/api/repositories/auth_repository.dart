import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';
import 'package:noa/models/api/auth_session_response.dart';
import 'package:noa/models/api/email_otp_request_response.dart';
import 'package:noa/models/api/email_verification_request_response.dart';
import 'package:noa/models/api/email_verification_status_response.dart';
import 'package:noa/models/api/email_verification_verify_response.dart';
import 'package:noa/models/api/json_read_helpers.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/models/api/user_profile_detail.dart';

final _log = Logger('AuthRepository');

/// REST API authentication repository.
///
/// Handles email OTP, OAuth, token refresh, logout, and profile fetching.
/// Stores JWT tokens in [SecureTokenStorage] on successful auth.
class AuthRepository {
  final Dio _dio;
  final SecureTokenStorage _tokenStorage;

  /// Invoked after JWT tokens are saved on login so session-expiry latch resets.
  final void Function()? onTokensSaved;

  AuthRepository({
    required Dio dio,
    required SecureTokenStorage tokenStorage,
    this.onTokensSaved,
  }) : _dio = dio,
       _tokenStorage = tokenStorage;

  // ─────────────────────────────────────────────────────────────────────────
  // Email OTP
  // ─────────────────────────────────────────────────────────────────────────

  /// Send OTP to the given email address.
  Future<EmailOtpRequestResponse> sendEmailOtp(
    String email, {
    String? name,
  }) async {
    _log.info('Sending email OTP to ${LogPayloadSanitizer.maskEmail(email)}');
    try {
      final response = await _dio.post(
        ApiEndpoints.emailLogin,
        data: {
          'email': email,
          if (name != null && name.isNotEmpty) 'name': name,
        },
      );

      // 201 (new session) and 202 (will replace other session) are both success.
      final code = response.statusCode ?? 0;
      if (code != 201 && code != 202 && (code < 200 || code >= 300)) {
        throw AuthException(
          'Unexpected OTP response ($code).',
          statusCode: code,
        );
      }

      final parsed = EmailOtpRequestResponse.fromJson(
        response.data as Map<String, dynamic>,
      );
      _log.info('OTP sent (HTTP $code): ${parsed.detail}');
      return parsed;
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Failed to send OTP');
    }
  }

  /// Verify OTP and obtain JWT tokens + user profile.
  Future<AuthResult> verifyEmailOtp({
    required String email,
    required String otp,
  }) async {
    _log.info('Verifying OTP for ${LogPayloadSanitizer.maskEmail(email)}');
    try {
      final response = await _dio.post(
        ApiEndpoints.otpVerify,
        data: {'email': email, 'otp': otp},
      );

      return await _parseAndStoreAuthResponse(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Failed to verify OTP');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // OAuth
  // ─────────────────────────────────────────────────────────────────────────

  /// Google sign-in via identity token.
  Future<AuthResult> loginWithGoogle({required String idToken}) async {
    _log.info('Google OAuth login');
    try {
      final response = await _dio.post(
        ApiEndpoints.loginGoogle,
        data: _oauthTokenBody(idToken),
      );
      return await _parseAndStoreAuthResponse(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Google sign-in failed');
    }
  }

  /// Apple sign-in via identity token.
  Future<AuthResult> loginWithApple({
    required String idToken,
    String? name,
  }) async {
    _log.info('Apple OAuth login');
    try {
      final response = await _dio.post(
        ApiEndpoints.loginApple,
        data: {
          ..._oauthTokenBody(idToken),
          if (name != null && name.isNotEmpty) 'name': name,
        },
      );
      return await _parseAndStoreAuthResponse(response.data);
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Apple sign-in failed');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Email verification (authenticated)
  // ─────────────────────────────────────────────────────────────────────────

  /// `GET /api/auth/email/verification/status/`.
  Future<EmailVerificationStatusResponse> fetchEmailVerificationStatus() async {
    _log.info('Fetching email verification status');
    try {
      final response = await _dio.get(ApiEndpoints.emailVerificationStatus);
      return EmailVerificationStatusResponse.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Failed to check email verification');
    }
  }

  /// `POST /api/auth/email/verification/request/`.
  Future<EmailVerificationRequestResponse> requestEmailVerificationOtp(
    String email,
  ) async {
    _log.info(
      'Requesting email verification OTP for '
      '${LogPayloadSanitizer.maskEmail(email)}',
    );
    try {
      final response = await _dio.post(
        ApiEndpoints.emailVerificationRequest,
        data: {'email': email},
      );
      return EmailVerificationRequestResponse.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Failed to send verification code');
    }
  }

  /// `POST /api/auth/email/verification/verify/`.
  Future<EmailVerificationVerifyResponse> verifyEmailVerificationOtp({
    required String email,
    required String otp,
  }) async {
    _log.info(
      'Verifying email verification OTP for '
      '${LogPayloadSanitizer.maskEmail(email)}',
    );
    try {
      final response = await _dio.post(
        ApiEndpoints.emailVerificationVerify,
        data: {'email': email, 'otp': otp, 'code': otp},
      );
      return EmailVerificationVerifyResponse.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on DioException catch (e) {
      throw _mapDioError(e, fallback: 'Failed to verify email');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Logout
  // ─────────────────────────────────────────────────────────────────────────

  /// Server half of logout, after the local session is already gone.
  ///
  /// Uses the logged-out account's own snapshotted tokens and never reads or
  /// clears local storage: by now the next account may already be signed in.
  /// The server revokes [refreshToken] and drops this phone's FCM token /
  /// device for that account. If the access token has expired it is renewed
  /// once from [refreshToken] (kept in memory only). Best effort — failures
  /// are logged, not thrown.
  Future<void> revokeSession({
    required String refreshToken,
    String? accessToken,
    String? fcmToken,
    String? deviceId,
  }) async {
    if (refreshToken.isEmpty) {
      return;
    }
    var access = accessToken;
    var refresh = refreshToken;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        await _dio.post(
          ApiEndpoints.authLogout,
          data: {
            'refresh': refresh,
            if (fcmToken != null && fcmToken.isNotEmpty) 'fcmToken': fcmToken,
            if (deviceId != null && deviceId.isNotEmpty) 'deviceId': deviceId,
          },
          options: _ownAuth(access),
        );
        _log.info('Server logout completed');
        return;
      } on DioException catch (e) {
        final expired = e.response?.statusCode == 401;
        if (!expired || attempt > 0) {
          _log.warning('Server logout failed: $e');
          return;
        }
        final renewed = await _renewForLogout(refresh);
        if (renewed == null) {
          _log.warning('Server logout failed: access expired, renew failed');
          return;
        }
        access = renewed.access;
        refresh = renewed.refresh;
      }
    }
  }

  Options _ownAuth(String? accessToken) {
    return Options(
      headers: {
        if (accessToken != null && accessToken.isNotEmpty)
          ApiConstants.authorizationHeader:
              '${ApiConstants.bearerPrefix}$accessToken',
      },
      extra: {ApiConstants.callerOwnsAuthExtra: true},
    );
  }

  /// New access (and possibly rotated refresh) for the logout call only.
  Future<({String access, String refresh})?> _renewForLogout(
    String refreshToken,
  ) async {
    try {
      final response = await _dio.post(
        ApiConstants.refreshEndpoint,
        data: {'refresh': refreshToken},
        options: Options(extra: {ApiConstants.callerOwnsAuthExtra: true}),
      );
      final data = response.data;
      if (data is! Map) {
        return null;
      }
      final access = data['access']?.toString() ?? '';
      if (access.isEmpty) {
        return null;
      }
      final rotated = data['refresh']?.toString() ?? '';
      return (
        access: access,
        refresh: rotated.isEmpty ? refreshToken : rotated,
      );
    } on DioException catch (e) {
      _log.fine('Logout token renew failed: $e');
      return null;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Response parsing
  // ─────────────────────────────────────────────────────────────────────────

  Map<String, dynamic> _oauthTokenBody(String idToken) {
    return {'idToken': idToken, 'id_token': idToken};
  }

  Future<AuthResult> _parseAndStoreAuthResponse(Object? raw) async {
    if (raw is! Map<String, dynamic>) {
      throw const AuthException('Unexpected authentication response');
    }

    final session = AuthSessionResponse.fromJson(raw);
    final userRaw = raw['user'];
    final user = userRaw is Map<String, dynamic>
        ? userProfileDetailFromApiJson(userRaw)
        : session.user;
    if (user.userId.isEmpty) {
      throw const AuthException('Authentication response missing user id');
    }

    final sessionWithUser = session.user == user
        ? session
        : session.copyWith(user: user);

    await _tokenStorage.saveTokens(
      accessToken: sessionWithUser.access,
      refreshToken: sessionWithUser.refresh,
      expiresAt: sessionWithUser.accessExpiresAtDateTime,
    );
    await _tokenStorage.saveUserId(user.userId);
    await AuthSessionStore.markLoggedIn(user.userId);
    onTokensSaved?.call();

    _log.info('Auth tokens stored');

    return AuthResult(sessionWithUser);
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Error handling
  // ─────────────────────────────────────────────────────────────────────────

  AuthException _mapDioError(DioException e, {required String fallback}) {
    final response = e.response;
    if (response == null) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return const AuthException('Request timed out. Please try again.');
      }
      if (e.type == DioExceptionType.connectionError) {
        // Synthetic ConnectivityInterceptor rejects use ApiException.network —
        // do not present those as a hard offline failure during login.
        final err = e.error;
        final blockedByGate =
            err is ApiException && err.message.contains('request blocked');
        if (blockedByGate) {
          return AuthException(fallback);
        }
        return const AuthException('No internet connection.');
      }
      return AuthException(fallback);
    }

    final statusCode = response.statusCode ?? 0;
    final data = response.data;

    if (data is Map<String, dynamic>) {
      final errorCode = readApiErrorCode(data);
      final message = data['message']?.toString();
      if (message != null && message.isNotEmpty) {
        if (errorCode == 'user_blocked' ||
            message.toLowerCase().contains('deactivated')) {
          return AuthException(message, statusCode: statusCode);
        }
        return AuthException(message, statusCode: statusCode);
      }
    }

    if (statusCode == 409 && data is Map<String, dynamic>) {
      final message = data['message']?.toString();
      if (message != null && message.isNotEmpty) {
        return AuthException(message, statusCode: statusCode);
      }
    }

    // 422 — validation / invalid OTP
    if (statusCode == 422 && data is Map<String, dynamic>) {
      final details = data['details'];
      if (details is Map) {
        final otp = details['otp'] ?? details['code'] ?? details['email'];
        if (otp is List && otp.isNotEmpty) {
          return AuthException(otp.first.toString(), statusCode: statusCode);
        }
        if (otp is String && otp.isNotEmpty) {
          return AuthException(otp, statusCode: statusCode);
        }
      }
      final message = data['message']?.toString();
      if (message != null && message.isNotEmpty) {
        return AuthException(message, statusCode: statusCode);
      }
    }

    // 400 — field-level validation errors
    if (statusCode == 400 && data is Map<String, dynamic>) {
      final messages = <String>[];
      for (final entry in data.entries) {
        if (isApiErrorMetaKey(entry.key)) {
          continue;
        }
        final value = entry.value;
        if (value is List) {
          messages.addAll(value.map((item) => item.toString()));
        } else if (value is String) {
          messages.add(value);
        }
      }
      if (messages.isNotEmpty) {
        return AuthException(messages.join('\n'), statusCode: statusCode);
      }
    }

    if (statusCode == 401) {
      final detail = data is Map ? data['detail']?.toString() : null;
      return AuthException(
        detail ?? 'Authentication failed.',
        statusCode: statusCode,
      );
    }

    if (statusCode == 403) {
      final detail = data is Map ? data['detail']?.toString() : null;
      return AuthException(detail ?? 'Access denied.', statusCode: statusCode);
    }

    if (statusCode == 429) {
      return AuthException(
        'Too many attempts. Please wait and try again.',
        statusCode: statusCode,
      );
    }

    if (statusCode >= 500) {
      return AuthException(
        'Server error. Please try again later.',
        statusCode: statusCode,
      );
    }

    if (data is Map<String, dynamic> && data['detail'] != null) {
      return AuthException(data['detail'].toString(), statusCode: statusCode);
    }

    return AuthException(fallback, statusCode: statusCode);
  }
}

/// Result of a successful authentication (OTP or OAuth).
class AuthResult {
  final AuthSessionResponse session;

  const AuthResult(this.session);

  String get userId => session.user.userId;

  UserProfileDetail get user => session.user;

  String get accessToken => session.access;

  String get refreshToken => session.refresh;

  int? get accessExpiresAt => session.accessExpiresAt;

  int? get refreshExpiresAt => session.refreshExpiresAt;
}

/// Authentication-specific exception with user-friendly messages.
class AuthException implements Exception {
  final String message;
  final int? statusCode;

  const AuthException(this.message, {this.statusCode});

  @override
  String toString() => 'AuthException: $message';
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final apiClient = ref.read(apiClientProvider);
  final tokenStorage = ref.read(secureTokenStorageProvider);

  return AuthRepository(
    dio: apiClient.dio,
    tokenStorage: tokenStorage,
    onTokensSaved: () {
      // New login session must be able to force-logout on a later replace.
      apiClient.accessTokenRefresher.clearAuthExpiredLatch();
    },
  );
});
