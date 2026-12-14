import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_constants.dart';
import 'package:noa/core/api/interceptors/auth_interceptor.dart';
import 'package:noa/core/storage/secure_token_storage.dart';
import 'package:noa/services/auth/access_token_refresher.dart';

/// Only the token getters matter here.
class _Storage implements SecureTokenStorage {
  _Storage({this.access, this.refresh});

  String? access;
  String? refresh;
  bool cleared = false;

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => refresh;

  @override
  Future<DateTime?> getTokenExpiresAt() async => null;

  @override
  Future<void> clearTokens() async {
    cleared = true;
    access = null;
    refresh = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers every request with [status]; records what was sent.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status);

  final int status;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode({'detail': 'x'}),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test(
    'caller-owned auth keeps its header and never refreshes on 401',
    () async {
      // The next account is signed in: its tokens are the stored ones.
      final storage = _Storage(access: 'next-access', refresh: null);
      var authExpired = false;
      final refreshDio = Dio()..httpClientAdapter = _Adapter(200);
      final refresher = AccessTokenRefresher(
        refreshDio: refreshDio,
        tokenStorage: storage,
        onAuthExpired: ({
          required bool sessionReplaced,
          required bool suspended,
        }) => authExpired = true,
      );
      final adapter = _Adapter(401);
      final dio = Dio()..httpClientAdapter = adapter;
      dio.interceptors.add(
        AuthInterceptor(
          tokenStorage: storage,
          tokenRefresher: refresher,
          dio: dio,
        ),
      );

      await expectLater(
        dio.post<dynamic>(
          '/api/auth/logout/',
          options: Options(
            headers: {ApiConstants.authorizationHeader: 'Bearer old-access'},
            extra: {ApiConstants.callerOwnsAuthExtra: true},
          ),
        ),
        throwsA(isA<DioException>()),
      );

      expect(adapter.requests, hasLength(1));
      expect(
        adapter.requests.single.headers[ApiConstants.authorizationHeader],
        'Bearer old-access',
      );
      expect(authExpired, isFalse);
      expect(storage.cleared, isFalse);
      expect(storage.access, 'next-access');
    },
  );
}
