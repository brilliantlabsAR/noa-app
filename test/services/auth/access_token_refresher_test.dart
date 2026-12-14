import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/access_token_refresher.dart';

class _FakeTokenStorage implements SecureTokenStorage {
  String? access = 'old-access';
  String? refresh = 'refresh-token';
  int clearCount = 0;

  @override
  Future<void> clearTokens() async {
    clearCount++;
    access = null;
    refresh = null;
  }

  @override
  Future<void> clearRealtimeApiKey() async {}

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<DateTime?> getTokenExpiresAt() async => null;

  @override
  Future<String?> getRealtimeApiKey() async => null;

  @override
  Future<String?> getUserId() async => 'user-1';

  @override
  Future<bool> hasSession() async => refresh != null && refresh!.isNotEmpty;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? expiresAt,
  }) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> saveRealtimeApiKey(String apiKey) async {}

  @override
  Future<void> saveUserId(String id) async {}
}

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this._handlers);

  final List<FutureOr<ResponseBody> Function(RequestOptions)> _handlers;
  int _index = 0;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (_index >= _handlers.length) {
      throw StateError('No more scripted responses');
    }
    return await _handlers[_index++](options);
  }
}

DioException _sessionReplacedException(RequestOptions options) {
  return DioException(
    requestOptions: options,
    response: Response(
      requestOptions: options,
      statusCode: 401,
      data: {
        'errorCode': 'authentication_failed',
        'message': 'Token belongs to a replaced login session.',
        'details': {
          'detail': 'Token belongs to a replaced login session.',
          'code': 'session_replaced',
        },
      },
    ),
    type: DioExceptionType.badResponse,
  );
}

void main() {
  group('AccessTokenRefresher.isSessionReplacedError', () {
    test('matches nested details.code session_replaced payload', () {
      final options = RequestOptions(path: ApiConstants.refreshEndpoint);
      expect(
        AccessTokenRefresher.isSessionReplacedError(
          _sessionReplacedException(options),
        ),
        isTrue,
      );
    });

    test('matches top-level code only', () {
      final options = RequestOptions(path: ApiConstants.refreshEndpoint);
      final e = DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 401,
          data: {'code': 'session_replaced'},
        ),
        type: DioExceptionType.badResponse,
      );
      expect(AccessTokenRefresher.isSessionReplacedError(e), isTrue);
    });

    test('returns false for unrelated auth errors', () {
      final options = RequestOptions(path: ApiConstants.refreshEndpoint);
      final e = DioException(
        requestOptions: options,
        response: Response(
          requestOptions: options,
          statusCode: 401,
          data: {
            'errorCode': 'authentication_failed',
            'message': 'Invalid token',
          },
        ),
        type: DioExceptionType.badResponse,
      );
      expect(AccessTokenRefresher.isSessionReplacedError(e), isFalse);
    });
  });

  group('AccessTokenRefresher.refreshAccessToken', () {
    test(
      'session-replaced triggers one logout callback and clears tokens',
      () async {
        final storage = _FakeTokenStorage();
        var expiredCalls = 0;
        var lastSessionReplaced = false;

        final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
        dio.httpClientAdapter = _ScriptedAdapter([
          (options) => throw _sessionReplacedException(options),
        ]);

        final refresher = AccessTokenRefresher(
          refreshDio: dio,
          tokenStorage: storage,
          onAuthExpired:
              ({required bool sessionReplaced, required bool suspended}) {
                expiredCalls++;
                lastSessionReplaced = sessionReplaced;
              },
        );

        final token = await refresher.refreshAccessToken();
        expect(token, isNull);
        expect(expiredCalls, 1);
        expect(lastSessionReplaced, isTrue);
        expect(storage.clearCount, 1);
        expect(refresher.authExpiredHandled, isTrue);

        // Concurrent / second failure must not double-fire while latch is set.
        dio.httpClientAdapter = _ScriptedAdapter([
          (options) => throw _sessionReplacedException(options),
        ]);
        storage.refresh = 'refresh-token';
        await refresher.refreshAccessToken();
        expect(expiredCalls, 1);
      },
    );

    test('clearAuthExpiredLatch allows a second expiry callback', () async {
      final storage = _FakeTokenStorage();
      var expiredCalls = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _ScriptedAdapter([
        (options) => throw _sessionReplacedException(options),
      ]);

      final refresher = AccessTokenRefresher(
        refreshDio: dio,
        tokenStorage: storage,
        onAuthExpired:
            ({required bool sessionReplaced, required bool suspended}) {
              expiredCalls++;
            },
      );

      await refresher.refreshAccessToken();
      expect(expiredCalls, 1);

      refresher.clearAuthExpiredLatch();
      storage.refresh = 'refresh-token';
      dio.httpClientAdapter = _ScriptedAdapter([
        (options) => throw _sessionReplacedException(options),
      ]);

      await refresher.refreshAccessToken();
      expect(expiredCalls, 2);
    });

    test('network DioException does not force logout', () async {
      final storage = _FakeTokenStorage();
      var expiredCalls = 0;

      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _ScriptedAdapter([
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionTimeout,
        ),
      ]);

      final refresher = AccessTokenRefresher(
        refreshDio: dio,
        tokenStorage: storage,
        onAuthExpired:
            ({required bool sessionReplaced, required bool suspended}) {
              expiredCalls++;
            },
      );

      final token = await refresher.refreshAccessToken();
      expect(token, isNull);
      expect(expiredCalls, 0);
      expect(storage.clearCount, 0);
      expect(storage.refresh, 'refresh-token');
      expect(refresher.authExpiredHandled, isFalse);
    });

    test('refresh and token save run inside the background task', () async {
      final storage = _FakeTokenStorage();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
      dio.httpClientAdapter = _ScriptedAdapter([
        (options) => ResponseBody.fromString(
          '{"access": "new-access", "refresh": "new-refresh"}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        ),
      ]);

      final names = <String>[];
      String? savedWhenTaskEnded;
      final refresher = AccessTokenRefresher(
        refreshDio: dio,
        tokenStorage: storage,
        runInBackground: <T>(name, action) async {
          names.add(name);
          final result = await action();
          savedWhenTaskEnded = storage.refresh;
          return result;
        },
      );

      final token = await refresher.refreshAccessToken();
      expect(token, 'new-access');
      expect(names, ['noa-token-refresh']);
      // The rotated pair is stored before the background time is given back.
      expect(savedWhenTaskEnded, 'new-refresh');
      expect(refresher.isRefreshing, isFalse);
    });
    test(
      'logout during a refresh: the old session is not saved back',
      () async {
        final storage = _FakeTokenStorage();
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
        dio.httpClientAdapter = _ScriptedAdapter([
          (options) async {
            // The user logs out while the refresh call is in flight.
            await storage.clearTokens();
            return ResponseBody.fromString(
              '{"access": "old-session-access", "refresh": "old-session-refresh"}',
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          },
        ]);
        final refresher = AccessTokenRefresher(
          refreshDio: dio,
          tokenStorage: storage,
        );

        final token = await refresher.refreshAccessToken();

        expect(token, isNull);
        expect(storage.access, isNull);
        expect(storage.refresh, isNull);
        expect(refresher.isRefreshing, isFalse);
      },
    );

    test(
      'new sign-in during a refresh: a stale 401 keeps the new session',
      () async {
        final storage = _FakeTokenStorage();
        var expiredCalls = 0;
        final dio = Dio(BaseOptions(baseUrl: 'https://example.test'));
        dio.httpClientAdapter = _ScriptedAdapter([
          (options) {
            // Another account signs in before the old refresh is answered.
            storage.access = 'user-b-access';
            storage.refresh = 'user-b-refresh';
            throw _sessionReplacedException(options);
          },
        ]);
        final refresher = AccessTokenRefresher(
          refreshDio: dio,
          tokenStorage: storage,
          onAuthExpired:
              ({required bool sessionReplaced, required bool suspended}) {
                expiredCalls++;
              },
        );

        final token = await refresher.refreshAccessToken();

        expect(token, isNull);
        expect(expiredCalls, 0);
        expect(storage.clearCount, 0);
        expect(storage.refresh, 'user-b-refresh');
      },
    );
  });
}
