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
  _Storage({this.access});

  String? access;

  @override
  Future<String?> getAccessToken() async => access;

  @override
  Future<String?> getRefreshToken() async => null;

  @override
  Future<DateTime?> getTokenExpiresAt() async => null;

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
  late _Storage storage;
  late _Adapter adapter;
  late Dio dio;

  setUp(() {
    storage = _Storage(access: 'secret-access');
    adapter = _Adapter(200);
    final refresher = AccessTokenRefresher(
      refreshDio: Dio()..httpClientAdapter = _Adapter(200),
      tokenStorage: storage,
    );
    dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/'))
      ..httpClientAdapter = adapter;
    dio.interceptors.add(
      AuthInterceptor(
        tokenStorage: storage,
        tokenRefresher: refresher,
        dio: dio,
      ),
    );
  });

  test('attaches the token to API paths', () async {
    await dio.get<dynamic>('/api/v1/me/');

    expect(
      adapter.requests.single.headers[ApiConstants.authorizationHeader],
      'Bearer secret-access',
    );
  });

  test('never attaches the token to another host', () async {
    await dio.get<dynamic>('https://evil.example.test/steal');

    expect(
      adapter.requests.single.headers.containsKey(
        ApiConstants.authorizationHeader,
      ),
      isFalse,
    );
  });

  test('never attaches the token over a different scheme or port', () async {
    await dio.get<dynamic>('http://api.example.test/api/v1/me/');
    await dio.get<dynamic>('https://api.example.test:8443/api/v1/me/');

    for (final request in adapter.requests) {
      expect(
        request.headers.containsKey(ApiConstants.authorizationHeader),
        isFalse,
      );
    }
  });

  test('isApiOrigin is false without a base URL', () {
    expect(AuthInterceptor.isApiOrigin(RequestOptions(path: '/x')), isFalse);
  });
}
