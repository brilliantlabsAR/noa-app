import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/repositories/auth_repository.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/secure_token_storage.dart';

class _FakeTokenStorage implements SecureTokenStorage {
  String? access;
  String? refresh;
  String? userId;
  String? realtimeApiKey;
  bool cleared = false;

  @override
  Future<void> clearTokens() async {
    cleared = true;
    access = null;
    refresh = null;
    userId = null;
    realtimeApiKey = null;
  }

  @override
  Future<void> clearRealtimeApiKey() async {
    realtimeApiKey = null;
  }

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<DateTime?> getTokenExpiresAt() async => null;

  @override
  Future<String?> getRealtimeApiKey() async => realtimeApiKey;

  @override
  Future<String?> getUserId() async => userId;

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
  Future<void> saveRealtimeApiKey(String apiKey) async {
    realtimeApiKey = apiKey;
  }

  @override
  Future<void> saveUserId(String id) async {
    userId = id;
  }
}

class _FakeDio implements Dio {
  _FakeDio(this.handler);

  final Future<Response<dynamic>> Function(String path, Object? data) handler;

  String? lastPath;
  Object? lastData;
  Options? lastOptions;
  final paths = <String>[];

  @override
  Future<Response<T>> post<T>(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    CancelToken? cancelToken,
    void Function(int, int)? onSendProgress,
    void Function(int, int)? onReceiveProgress,
  }) async {
    lastPath = path;
    lastData = data;
    lastOptions = options;
    paths.add(path);
    final response = await handler(path, data);
    return Response<T>(
      requestOptions: response.requestOptions,
      data: response.data as T?,
      statusCode: response.statusCode,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    AuthSessionStore.debugMarkLoggedIn = (_) async {};
    AuthSessionStore.debugMarkLoggedOut = () async {};
  });

  tearDown(() {
    AuthSessionStore.debugMarkLoggedIn = null;
    AuthSessionStore.debugMarkLoggedOut = null;
  });

  test('verifyEmailOtp uses otp verify path and stores tokens', () async {
    final storage = _FakeTokenStorage();
    final dio = _FakeDio((path, data) async {
      return Response(
        requestOptions: RequestOptions(path: path),
        data: {
          'access': 'access-token',
          'refresh': 'refresh-token',
          'user': {
            'userId': 'user-1',
            'email': 'a@b.com',
            'isUserOnboarded': true,
          },
        },
      );
    });

    final repository = AuthRepository(dio: dio, tokenStorage: storage);
    final result = await repository.verifyEmailOtp(
      email: 'a@b.com',
      otp: '123456',
    );

    expect(dio.lastPath, ApiEndpoints.otpVerify);
    expect(dio.lastData, {'email': 'a@b.com', 'otp': '123456'});
    expect(result.userId, 'user-1');
    expect(result.user.email, 'a@b.com');
    expect(result.user.isUserOnboarded, isTrue);
    expect(storage.access, 'access-token');
    expect(storage.userId, 'user-1');
  });

  test('loginWithGoogle posts to dedicated endpoint with id_token', () async {
    final storage = _FakeTokenStorage();
    final dio = _FakeDio((path, data) async {
      return Response(
        requestOptions: RequestOptions(path: path),
        data: {
          'access': 'a',
          'refresh': 'r',
          'user': {'userId': 'g1'},
        },
      );
    });

    final repository = AuthRepository(dio: dio, tokenStorage: storage);
    await repository.loginWithGoogle(idToken: 'google-jwt');

    expect(dio.lastPath, ApiEndpoints.loginGoogle);
    final body = dio.lastData! as Map<String, dynamic>;
    expect(body['id_token'], 'google-jwt');
    expect(body['idToken'], 'google-jwt');
  });

  group('revokeSession', () {
    Response<dynamic> ok(String path, Object? data) => Response(
      requestOptions: RequestOptions(path: path),
      data: data,
    );

    DioException unauthorized(String path) {
      final options = RequestOptions(path: path);
      return DioException(
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 401),
        type: DioExceptionType.badResponse,
      );
    }

    test('sends the old account tokens and never touches storage', () async {
      // The next account is already signed in on this phone.
      final storage = _FakeTokenStorage()
        ..access = 'next-access'
        ..refresh = 'next-refresh';
      final dio = _FakeDio((path, data) async => ok(path, {'ok': true}));

      await AuthRepository(dio: dio, tokenStorage: storage).revokeSession(
        refreshToken: 'old-refresh',
        accessToken: 'old-access',
        fcmToken: 'fcm-1',
        deviceId: 'device-1',
      );

      expect(dio.lastPath, ApiEndpoints.authLogout);
      expect(dio.lastData, {
        'refresh': 'old-refresh',
        'fcmToken': 'fcm-1',
        'deviceId': 'device-1',
      });
      expect(
        dio.lastOptions!.headers![ApiConstants.authorizationHeader],
        'Bearer old-access',
      );
      expect(dio.lastOptions!.extra![ApiConstants.callerOwnsAuthExtra], true);
      expect(storage.cleared, isFalse);
      expect(storage.access, 'next-access');
    });

    test(
      'expired access: renews once from the old refresh, then logs out',
      () async {
        final storage = _FakeTokenStorage();
        var logoutCalls = 0;
        final dio = _FakeDio((path, data) async {
          if (path == ApiConstants.refreshEndpoint) {
            return ok(path, {'access': 'renewed', 'refresh': 'rotated'});
          }
          logoutCalls++;
          if (logoutCalls == 1) {
            throw unauthorized(path);
          }
          return ok(path, {'ok': true});
        });

        await AuthRepository(
          dio: dio,
          tokenStorage: storage,
        ).revokeSession(refreshToken: 'old-refresh', accessToken: 'expired');

        expect(dio.paths, [
          ApiEndpoints.authLogout,
          ApiConstants.refreshEndpoint,
          ApiEndpoints.authLogout,
        ]);
        expect(dio.lastData, containsPair('refresh', 'rotated'));
        expect(
          dio.lastOptions!.headers![ApiConstants.authorizationHeader],
          'Bearer renewed',
        );
        // Renewed tokens are for this call only.
        expect(storage.access, isNull);
      },
    );

    test('offline: gives up quietly without clearing storage', () async {
      final storage = _FakeTokenStorage()..refresh = 'next-refresh';
      final dio = _FakeDio((path, data) async {
        throw DioException(
          requestOptions: RequestOptions(path: path),
          type: DioExceptionType.connectionError,
          error: 'offline',
        );
      });

      await AuthRepository(
        dio: dio,
        tokenStorage: storage,
      ).revokeSession(refreshToken: 'old-refresh', accessToken: 'old-access');

      expect(dio.paths, [ApiEndpoints.authLogout]);
      expect(storage.cleared, isFalse);
      expect(storage.refresh, 'next-refresh');
    });
  });
}
