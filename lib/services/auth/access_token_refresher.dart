import 'dart:async';

import 'package:dio/dio.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/ios_background_task.dart';

final _log = Logger('AccessTokenRefresher');

/// Called after tokens are cleared. [sessionReplaced] is true when the server
/// rejected the refresh because another login took over the session.
typedef AuthExpiredCallback = void Function({
  required bool sessionReplaced,
  required bool suspended,
});

/// Proactive and reactive JWT refresh shared by [AuthInterceptor] and WebSocket.
///
/// Uses a bare [refreshDio] (no auth/queue interceptors) so refresh never
/// deadlocks with [AuthInterceptor] on the app Dio client.
class AccessTokenRefresher {
  AccessTokenRefresher({
    required Dio refreshDio,
    required SecureTokenStorage tokenStorage,
    AuthExpiredCallback? onAuthExpired,
    BackgroundTaskRunner? runInBackground,
  }) : _refreshDio = refreshDio,
       _tokenStorage = tokenStorage,
       _onAuthExpired = onAuthExpired,
       _runInBackground = runInBackground ?? IosBackgroundTask.run;

  final Dio _refreshDio;
  final SecureTokenStorage _tokenStorage;
  final AuthExpiredCallback? _onAuthExpired;
  final BackgroundTaskRunner _runInBackground;

  bool _isRefreshing = false;
  Completer<String?>? _refreshCompleter;
  bool _authExpiredHandled = false;

  bool get isRefreshing => _isRefreshing;

  /// Whether auth expiry was already handled for the current session lifetime.
  /// Visible for tests.
  bool get authExpiredHandled => _authExpiredHandled;

  /// Call after login token save and on logout so the next session can expire
  /// again (long-lived [AccessTokenRefresher] must not keep a sticky latch).
  void clearAuthExpiredLatch() {
    _authExpiredHandled = false;
  }

  /// Waits for an in-flight refresh, or returns the current access token.
  Future<String?> waitForRefresh() async {
    if (_isRefreshing && _refreshCompleter != null) {
      return _refreshCompleter!.future;
    }
    return _tokenStorage.getAccessToken();
  }

  /// Returns a usable access token, refreshing when near expiry.
  Future<String?> ensureFreshAccessToken({
    Duration refreshMargin = ApiConstants.accessTokenRefreshMargin,
  }) async {
    final token = await _tokenStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    final expiresAt = await _tokenStorage.getTokenExpiresAt();
    if (expiresAt == null) {
      return token;
    }

    final now = DateTime.now().toUtc();
    if (now.isBefore(expiresAt.subtract(refreshMargin))) {
      return token;
    }

    _log.fine('Access token near expiry — refreshing before connect');
    return refreshAccessToken();
  }

  /// Force refresh (401 recovery or proactive reconnect).
  Future<String?> refreshAccessToken() async {
    if (_isRefreshing && _refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    _isRefreshing = true;
    _refreshCompleter = Completer<String?>();

    // The server rotates the refresh token as soon as it gets this call. If
    // iOS suspends Noa before the response is saved, the app keeps the old,
    // now-blacklisted token and the next refresh signs the user out. Ask for
    // background time so the call and the save finish.
    return _runInBackground('noa-token-refresh', _refreshNow);
  }

  Future<String?> _refreshNow() async {
    String? sentRefreshToken;
    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      sentRefreshToken = refreshToken;
      if (refreshToken == null || refreshToken.isEmpty) {
        _handleAuthExpired(sessionReplaced: false);
        _completeRefresh(null);
        return null;
      }

      final response = await _refreshDio.post(
        ApiConstants.refreshEndpoint,
        data: {'refresh': refreshToken},
        options: Options(
          headers: {
            ApiConstants.contentTypeHeader: ApiConstants.contentTypeJson,
          },
        ),
      );

      // Logout or another sign-in during the call replaced the stored
      // tokens: this answer belongs to the old session, so it is dropped.
      if (await _sessionChangedSince(refreshToken)) {
        _completeRefresh(null);
        return null;
      }

      if (response.statusCode == 200 && response.data is Map) {
        final data = Map<String, dynamic>.from(
          (response.data as Map).map(
            (key, value) => MapEntry(key.toString(), value),
          ),
        );
        final newAccessToken = data['access'] as String?;
        final newRefreshToken = data['refresh'] as String? ?? refreshToken;

        if (newAccessToken != null && newAccessToken.isNotEmpty) {
          final accessExpiresAt = _readEpochSeconds(data['accessExpiresAt']);
          await _tokenStorage.saveTokens(
            accessToken: newAccessToken,
            refreshToken: newRefreshToken,
            expiresAt: accessExpiresAt != null
                ? DateTime.fromMillisecondsSinceEpoch(
                    accessExpiresAt * 1000,
                    isUtc: true,
                  )
                : null,
          );
          _authExpiredHandled = false;
          _completeRefresh(newAccessToken);
          return newAccessToken;
        }
      }

      _handleAuthExpired(sessionReplaced: false);
      _completeRefresh(null);
      return null;
    } on DioException catch (e, st) {
      final suspended = isAccountSuspendedError(e);
      _log.warning('Token refresh failed', e, st);
      final sessionReplaced = isSessionReplacedError(e);
      final status = e.response?.statusCode;
      final isAuthFailure =
          suspended || sessionReplaced || status == 401 || status == 403;
      if (isAuthFailure && await _sessionChangedSince(sentRefreshToken)) {
        // The rejected token is from a session that already ended.
        _completeRefresh(null);
        return null;
      }
      if (isAuthFailure) {
        // Old device or suspended account: clear tokens and log out now.
        _handleAuthExpired(
          sessionReplaced: sessionReplaced,
          suspended: suspended,
        );
      } else {
        // Network / timeout / 5xx — keep session; caller can retry later.
        _log.info(
          'Token refresh failed without auth rejection '
          '(type=${e.type}, status=$status) — keeping session',
        );
      }
      _completeRefresh(null);
      return null;
    } catch (e, st) {
      _log.warning('Token refresh failed', e, st);
      // Unexpected non-Dio failure — do not force logout.
      _completeRefresh(null);
      return null;
    }
  }

  /// Whether the stored refresh token is no longer [sent] (logout cleared it,
  /// or a new sign-in replaced it) while a refresh was in flight.
  Future<bool> _sessionChangedSince(String? sent) async {
    if (sent == null) {
      return false;
    }
    try {
      return await _tokenStorage.getRefreshToken() != sent;
    } catch (_) {
      return false;
    }
  }

  void _completeRefresh(String? token) {
    _isRefreshing = false;
    if (_refreshCompleter != null && !_refreshCompleter!.isCompleted) {
      _refreshCompleter!.complete(token);
    }
    _refreshCompleter = null;
  }

  void _handleAuthExpired({
    required bool sessionReplaced,
    bool suspended = false,
  }) {
    if (_authExpiredHandled) {
      return;
    }
    _authExpiredHandled = true;
    unawaited(_tokenStorage.clearTokens());
    _onAuthExpired?.call(
      sessionReplaced: sessionReplaced,
      suspended: suspended,
    );
  }

  /// The server ended this session outside a refresh: a suspended access
  /// token on any API call, or the socket's `auth.session.replaced`.
  void expireSession({required bool suspended}) {
    _handleAuthExpired(sessionReplaced: !suspended, suspended: suspended);
  }

  /// The server rejected these credentials for good (socket
  /// `auth.session.invalid`): sign out, not as a replaced session.
  void rejectCredentials() {
    _handleAuthExpired(sessionReplaced: false);
  }

  /// The server suspended this account (`errorCode: account_suspended`).
  /// Only this explicit code means suspended — not any 401.
  static bool isAccountSuspendedError(DioException e) {
    final data = e.response?.data;
    if (data is! Map) {
      return false;
    }
    final details = data['details'];
    return data['errorCode'] == 'account_suspended' ||
        data['code'] == 'account_suspended' ||
        (details is Map && details['errorCode'] == 'account_suspended');
  }

  /// Whether a refresh/API error indicates another login replaced this session.
  static bool isSessionReplacedError(DioException e) {
    final data = e.response?.data;
    final haystacks = <String>[];
    if (data is Map) {
      for (final key in ['message', 'detail', 'errorCode', 'code', 'error']) {
        final v = data[key]?.toString();
        if (v != null && v.isNotEmpty) {
          haystacks.add(v);
        }
      }
      final details = data['details'];
      if (details is Map) {
        for (final key in ['code', 'detail', 'message', 'errorCode']) {
          final v = details[key]?.toString();
          if (v != null && v.isNotEmpty) {
            haystacks.add(v);
          }
        }
      } else if (details != null) {
        haystacks.add(details.toString());
      }
    } else if (data != null) {
      haystacks.add(data.toString());
    }
    final blob = haystacks.join(' ').toLowerCase();
    return blob.contains('replaced login session') ||
        blob.contains('session_replaced');
  }

  static int? _readEpochSeconds(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is num) {
      return raw.toInt();
    }
    return null;
  }
}
