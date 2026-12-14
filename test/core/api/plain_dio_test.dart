import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/plain_dio.dart';

void main() {
  group('plainDio', () {
    test('has no base URL, so relative paths never reach the Noa API', () {
      expect(plainDio.options.baseUrl, isEmpty);
    });

    test('sends no auth header of its own', () {
      final names = plainDio.options.headers.keys.map((k) => k.toLowerCase());
      expect(names, isNot(contains('authorization')));
    });

    test('carries only the interceptors a fresh Dio has', () {
      // Auth, retry and error mapping must stay on ApiClient's instance.
      List<Type> types(Dio dio) =>
          dio.interceptors.map((i) => i.runtimeType).toList();
      expect(types(plainDio), types(Dio()));
    });
  });
}
