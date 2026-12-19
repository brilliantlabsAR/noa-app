import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/interceptors/app_check_interceptor.dart';

/// Runs one request through [interceptor] and returns the headers it set.
Future<Map<String, dynamic>> _headersFor(
  AppCheckInterceptor interceptor,
) async {
  final options = RequestOptions(path: '/api/auth/login/email/');
  final handler = RequestInterceptorHandler();
  await interceptor.onRequest(options, handler);
  return options.headers;
}

void main() {
  group('AppCheckInterceptor headers', () {
    test('sends the token when the SDK has one', () async {
      final interceptor = AppCheckInterceptor(
        tokenSource: () async => 'tok',
        isAndroid: false,
        usesDebugProvider: false,
      );

      final headers = await _headersFor(interceptor);

      expect(headers[AppCheckInterceptor.tokenHeader], 'tok');
      expect(headers.containsKey(AppCheckInterceptor.errorHeader), isFalse);
    });

    test('sends the reason, not a token, when there is none', () async {
      final interceptor = AppCheckInterceptor(
        tokenSource: () async => null,
        isAndroid: false,
        usesDebugProvider: false,
      );

      final headers = await _headersFor(interceptor);

      expect(headers.containsKey(AppCheckInterceptor.tokenHeader), isFalse);
      expect(headers[AppCheckInterceptor.errorHeader], 'no_token');
    });

    test('asks again soon after a first failure, then waits longer', () async {
      var calls = 0;
      var now = DateTime(2026, 12, 11, 10);
      final interceptor = AppCheckInterceptor(
        tokenSource: () async {
          calls++;
          if (calls <= 2) {
            throw FirebaseException(
              plugin: 'firebase_app_check',
              message: 'Integrity API error (-1): API_NOT_AVAILABLE',
            );
          }
          return 'tok';
        },
        isAndroid: true,
        usesDebugProvider: false,
        now: () => now,
      );

      Future<String?> errorNow() async =>
          (await _headersFor(interceptor))[AppCheckInterceptor.errorHeader]
              as String?;

      expect(await errorNow(), 'play_integrity_failed');
      now = now.add(const Duration(seconds: 5));
      expect(await errorNow(), 'play_integrity_failed');
      expect(calls, 1);

      // A first failure is reused only briefly.
      now = now.add(AppCheckInterceptor.firstRetryAfterFailure);
      expect(await errorNow(), 'play_integrity_failed');
      expect(calls, 2);

      // A second failure in a row is reused for the longer wait.
      now = now.add(const Duration(seconds: 30));
      expect(await errorNow(), 'play_integrity_failed');
      expect(calls, 2);

      now = now.add(AppCheckInterceptor.retryAfterFailure);
      expect(
        (await _headersFor(interceptor))[AppCheckInterceptor.tokenHeader],
        'tok',
      );
      expect(calls, 3);
    });

    test('asks again when the clock moved backward', () async {
      var calls = 0;
      var now = DateTime(2026, 12, 11, 10);
      final interceptor = AppCheckInterceptor(
        tokenSource: () async {
          calls++;
          if (calls == 1) {
            throw FirebaseException(
              plugin: 'firebase_app_check',
              message: 'Attestation failed',
            );
          }
          return 'tok';
        },
        isAndroid: false,
        usesDebugProvider: false,
        now: () => now,
      );

      expect(
        (await _headersFor(interceptor))[AppCheckInterceptor.errorHeader],
        'app_attest_failed',
      );
      now = now.subtract(const Duration(hours: 1));
      expect(
        (await _headersFor(interceptor))[AppCheckInterceptor.tokenHeader],
        'tok',
      );
      expect(calls, 2);
    });

    test('concurrent requests share one token fetch', () async {
      var calls = 0;
      final gate = Completer<String?>();
      final interceptor = AppCheckInterceptor(
        tokenSource: () {
          calls++;
          return gate.future;
        },
        isAndroid: false,
        usesDebugProvider: false,
      );

      final first = _headersFor(interceptor);
      final second = _headersFor(interceptor);
      gate.complete('tok');

      expect((await first)[AppCheckInterceptor.tokenHeader], 'tok');
      expect((await second)[AppCheckInterceptor.tokenHeader], 'tok');
      expect(calls, 1);
    });
  });

  group('AppCheckInterceptor.reasonFor', () {
    String reason(Object error, {bool isAndroid = false, bool debug = false}) =>
        AppCheckInterceptor.reasonFor(
          error,
          isAndroid: isAndroid,
          usesDebugProvider: debug,
        );

    FirebaseException firebase(String message) =>
        FirebaseException(plugin: 'firebase_app_check', message: message);

    test('timeouts and network errors', () {
      expect(reason(TimeoutException('slow')), 'timeout');
      expect(reason(const SocketException('down')), 'network');
      expect(reason(firebase('NETWORK_ERROR'), isAndroid: true), 'network');
      expect(
        reason(firebase('The Internet connection appears to be offline.')),
        'network',
      );
    });

    test('Android without Google Play services', () {
      expect(
        reason(
          firebase('Integrity API error (-2): PLAY_STORE_NOT_FOUND'),
          isAndroid: true,
        ),
        'play_services_unavailable',
      );
      expect(
        reason(
          firebase('Integrity API error (-9): PLAY_SERVICES_NOT_FOUND'),
          isAndroid: true,
        ),
        'play_services_unavailable',
      );
    });

    test('other Android and iOS failures', () {
      expect(
        reason(firebase('App attestation failed.'), isAndroid: true),
        'play_integrity_failed',
      );
      expect(
        reason(firebase('App Attest is not supported on this device')),
        'app_attest_unsupported',
      );
      expect(reason(firebase('Attestation failed')), 'app_attest_failed');
    });

    test('iOS App Attest failures keep the SDK failure reason', () {
      const prefix =
          'The operation couldn’t be completed. Failed to attest the '
          'validity of the generated cryptographic key '
          '(`attestKey:clientDataHash:completionHandler:`); keyId.length = 44, '
          'clientDataHash = AbC1/+=, systemVersion = 26.2; ';
      expect(
        reason(
          firebase(
            '${prefix}DCErrorServerUnavailable - An error that indicates a '
            'failed attempt to contact the App Attest service during an '
            'attestation.',
          ),
        ),
        'app_attest_server_unavailable',
      );
      expect(
        reason(firebase('${prefix}DCErrorInvalidKey - An error caused by a')),
        'app_attest_invalid_key',
      );
      expect(
        reason(firebase('${prefix}DCErrorInvalidInput - An error code')),
        'app_attest_invalid_input',
      );
      expect(
        reason(firebase('${prefix}DCErrorUnknownSystemFailure - A failure')),
        'app_attest_system_failure',
      );
      expect(
        reason(
          firebase(
            'The operation couldn’t be completed. The server responded with '
            'an error:\n - URL: https://firebaseappcheck.googleapis.com/v1/'
            'projects/x/apps/y:exchangeAppAttestAttestation\n'
            ' - HTTP status code: 403\n - Response body: {}',
          ),
        ),
        'app_attest_http_403',
      );
      expect(reason(firebase('Keychain access error.')), 'app_attest_keychain');
    });

    test('debug provider failures are named as such', () {
      expect(
        reason(
          firebase('App attestation failed.'),
          isAndroid: true,
          debug: true,
        ),
        'debug_provider_failed',
      );
    });

    test('every reason fits the server format', () {
      final reasons = [
        reason(TimeoutException('x')),
        reason(firebase('x'), isAndroid: true),
        reason(firebase('x')),
        reason(firebase('unsupported')),
        reason(firebase('x'), debug: true),
        reason(firebase('PLAY_SERVICES_NOT_FOUND'), isAndroid: true),
        reason(firebase('DCErrorServerUnavailable')),
        reason(firebase('DCErrorUnknownSystemFailure')),
        reason(firebase('HTTP status code: 503')),
      ];
      for (final r in reasons) {
        expect(r, matches(RegExp(r'^[a-z0-9_]{1,40}$')));
      }
    });
  });
}
