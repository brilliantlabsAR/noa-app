import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/services/thestage_device_key_auth.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

const _channel = MethodChannel('qlip_sdk');

/// Real [DeviceRegistration] via the SDK's own channel parsing.
Future<DeviceRegistration> _registration() async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, (call) async {
        return {
          'client_id': 'client-test',
          'device_id': 'dev-1',
          'key_id': 'key-1',
          'platform': 'APPLE',
        };
      });
  final reg = await QlipSdk.deviceRegistration(clientId: 'client-test');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, null);
  return reg;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TheStageDeviceKeyAuth.usesDevelopmentKey', () {
    test('Google Play install uses the production key', () {
      expect(
        TheStageDeviceKeyAuth.usesDevelopmentKey('com.android.vending'),
        isFalse,
      );
    });

    test('adb, flutter run or a shared APK use a development key', () {
      for (final installer in [
        null,
        '',
        'com.android.shell',
        'com.google.android.packageinstaller',
        'com.google.android.apps.nbu.files',
      ]) {
        expect(
          TheStageDeviceKeyAuth.usesDevelopmentKey(installer),
          isTrue,
          reason: 'installer=$installer',
        );
      }
    });
  });

  group('DeviceKeyConfirmResult.fromResponse', () {
    DeviceKeyConfirmOutcome outcome(int? status, [Object? body]) =>
        DeviceKeyConfirmResult.fromResponse(status, body).outcome;

    test('200 confirmed', () {
      expect(
        outcome(200, {'confirmed': true}),
        DeviceKeyConfirmOutcome.confirmed,
      );
    });

    test('200 without confirmed is not treated as success', () {
      expect(outcome(200, {}), DeviceKeyConfirmOutcome.invalid);
    });

    test('400 invalid / platform_not_supported', () {
      expect(
        outcome(400, {'code': 'invalid'}),
        DeviceKeyConfirmOutcome.invalid,
      );
      expect(
        outcome(400, {'code': 'platform_not_supported'}),
        DeviceKeyConfirmOutcome.invalid,
      );
    });

    test('401 / 403 auth', () {
      expect(outcome(401), DeviceKeyConfirmOutcome.auth);
      expect(outcome(403), DeviceKeyConfirmOutcome.auth);
    });

    test('429 switches on code', () {
      expect(
        outcome(429, {'code': 'device_limit', 'errorCode': 'x'}),
        DeviceKeyConfirmOutcome.deviceLimit,
      );
      expect(
        outcome(429, {'code': 'rate_limited'}),
        DeviceKeyConfirmOutcome.rateLimited,
      );
    });

    test('502 / 503 / no response', () {
      expect(outcome(502), DeviceKeyConfirmOutcome.theStageRejected);
      expect(outcome(503), DeviceKeyConfirmOutcome.unavailable);
      expect(outcome(null), DeviceKeyConfirmOutcome.network);
    });

    test('reads message and retry_after', () {
      final r = DeviceKeyConfirmResult.fromResponse(429, {
        'code': 'rate_limited',
        'message': 'Slow down',
        'retry_after': 12,
      });
      expect(r.code, 'rate_limited');
      expect(r.message, 'Slow down');
      expect(r.retryAfter, const Duration(seconds: 12));
    });
  });

  group('TheStageDeviceKeyAuth', () {
    late DeviceRegistration reg;
    final now = DateTime(2026, 11, 23, 12);

    setUpAll(() async {
      reg = await _registration();
    });

    test('registered install: initialize once, no registration', () async {
      var inits = 0;
      var registers = 0;
      final auth = TheStageDeviceKeyAuth(
        initialize: () async => inits++,
        register: () async {
          registers++;
          return reg;
        },
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.confirmed),
      );
      await auth.initializeWithRegistration();
      expect(inits, 1);
      expect(registers, 0);
    });

    test('reinstall: missing App Attest key registers a new one', () async {
      var inits = 0;
      var registers = 0;
      final auth = TheStageDeviceKeyAuth(
        initialize: () async {
          inits++;
          if (inits == 1) {
            throw PlatformException(
              code: 'QLIP_SDK_ERROR',
              message:
                  'Token validation failed: Device key operation failed: '
                  'The operation couldn’t be completed. '
                  '(com.apple.devicecheck.error error 2.)',
            );
          }
        },
        register: () async {
          registers++;
          return reg;
        },
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.confirmed),
      );
      await auth.initializeWithRegistration();
      expect(registers, 1);
      expect(inits, 2);
    });

    test('other SDK errors back off without registering', () async {
      var registers = 0;
      final auth = TheStageDeviceKeyAuth(
        initialize: () async =>
            throw PlatformException(code: 'QLIP_SDK_ERROR', message: 'offline'),
        register: () async {
          registers++;
          return reg;
        },
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.confirmed),
      );
      await expectLater(
        auth.initializeWithRegistration(),
        throwsA(
          isA<DeviceKeyAuthException>().having(
            (e) => e.retryAt,
            'retryAt',
            isNotNull,
          ),
        ),
      );
      expect(registers, 0);
    });

    test('first launch: register, confirm, initialize again', () async {
      var inits = 0;
      DeviceRegistration? confirmed;
      final auth = TheStageDeviceKeyAuth(
        initialize: () async {
          inits++;
          if (inits == 1) {
            throw DeviceNotRegisteredException(message: 'new');
          }
        },
        register: () async => reg,
        confirm: (r) async {
          confirmed = r;
          return const DeviceKeyConfirmResult(
            DeviceKeyConfirmOutcome.confirmed,
          );
        },
      );
      await auth.initializeWithRegistration();
      expect(inits, 2);
      expect(confirmed?.deviceId, 'dev-1');
      expect(confirmed?.keyId, 'key-1');
    });

    test('still not registered after confirm: no loop, no retry', () async {
      var inits = 0;
      var registers = 0;
      final auth = TheStageDeviceKeyAuth(
        initialize: () async {
          inits++;
          throw DeviceNotRegisteredException(message: 'refused');
        },
        register: () async {
          registers++;
          return reg;
        },
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.confirmed),
      );
      await expectLater(
        auth.initializeWithRegistration(),
        throwsA(
          isA<DeviceKeyAuthException>().having(
            (e) => e.retryAt,
            'retryAt',
            isNull,
          ),
        ),
      );
      expect(inits, 2);
      expect(registers, 1);
    });

    Future<DeviceKeyAuthException> failWith(
      DeviceKeyConfirmResult result,
    ) async {
      final auth = TheStageDeviceKeyAuth(
        initialize: () async =>
            throw DeviceNotRegisteredException(message: 'new'),
        register: () async => reg,
        confirm: (_) async => result,
        now: () => now,
      );
      try {
        await auth.initializeWithRegistration();
      } on DeviceKeyAuthException catch (e) {
        return e;
      }
      fail('expected DeviceKeyAuthException');
    }

    test('400 and 502 wait for the next launch', () async {
      final invalid = await failWith(
        const DeviceKeyConfirmResult(
          DeviceKeyConfirmOutcome.invalid,
          code: 'invalid',
        ),
      );
      expect(invalid.retryAt, isNull);
      final rejected = await failWith(
        const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.theStageRejected),
      );
      expect(rejected.retryAt, isNull);
    });

    test('503 / auth / network back off', () async {
      for (final o in [
        DeviceKeyConfirmOutcome.unavailable,
        DeviceKeyConfirmOutcome.auth,
        DeviceKeyConfirmOutcome.network,
      ]) {
        final e = await failWith(DeviceKeyConfirmResult(o));
        expect(e.retryAt, now.add(const Duration(seconds: 30)), reason: '$o');
      }
    });

    test('device_limit backs off and shows the server message', () async {
      final e = await failWith(
        const DeviceKeyConfirmResult(
          DeviceKeyConfirmOutcome.deviceLimit,
          code: 'device_limit',
          message: 'Too many devices.',
        ),
      );
      expect(e.userMessage, 'Too many devices.');
      expect(e.retryAt, now.add(const Duration(hours: 1)));
    });

    test('rate_limited honours retry_after', () async {
      final e = await failWith(
        const DeviceKeyConfirmResult(
          DeviceKeyConfirmOutcome.rateLimited,
          retryAfter: Duration(minutes: 5),
        ),
      );
      expect(e.retryAt, now.add(const Duration(minutes: 5)));
    });

    test('backoff grows on repeated failures and is capped', () async {
      final auth = TheStageDeviceKeyAuth(
        initialize: () async =>
            throw DeviceNotRegisteredException(message: 'new'),
        register: () async => reg,
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.unavailable),
        now: () => now,
      );
      final waits = <Duration>[];
      for (var i = 0; i < 7; i++) {
        try {
          await auth.initializeWithRegistration();
        } on DeviceKeyAuthException catch (e) {
          waits.add(e.retryAt!.difference(now));
        }
      }
      expect(waits.first, const Duration(seconds: 30));
      expect(waits[1], const Duration(seconds: 60));
      expect(waits.last, const Duration(minutes: 10));
    });

    test('unsupported device / rejected registration: no retry', () async {
      for (final error in <Exception>[
        DeviceNotSupportedException(message: 'sim'),
        DeviceRegistrationRejectedException(message: 'no'),
      ]) {
        var confirms = 0;
        final auth = TheStageDeviceKeyAuth(
          initialize: () async =>
              throw DeviceNotRegisteredException(message: 'new'),
          register: () async => throw error,
          confirm: (_) async {
            confirms++;
            return const DeviceKeyConfirmResult(
              DeviceKeyConfirmOutcome.confirmed,
            );
          },
        );
        await expectLater(
          auth.initializeWithRegistration(),
          throwsA(
            isA<DeviceKeyAuthException>().having(
              (e) => e.retryAt,
              'retryAt',
              isNull,
            ),
          ),
        );
        expect(confirms, 0);
      }
    });

    test('offline first initialize is retryable', () async {
      final auth = TheStageDeviceKeyAuth(
        initialize: () async =>
            throw PlatformException(code: 'QLIP_SDK_ERROR', message: 'offline'),
        register: () async => reg,
        confirm: (_) async =>
            const DeviceKeyConfirmResult(DeviceKeyConfirmOutcome.confirmed),
        now: () => now,
      );
      await expectLater(
        auth.initializeWithRegistration(),
        throwsA(
          isA<DeviceKeyAuthException>().having(
            (e) => e.retryAt,
            'retryAt',
            isNotNull,
          ),
        ),
      );
    });
  });

  group('QlipSdk channel mapping', () {
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null);
    });

    test('initialize sends client_id only when set', () async {
      final calls = <Object?>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            calls.add(call.arguments);
            return null;
          });
      await QlipSdk.initialize(apiToken: 'tok');
      await QlipSdk.initialize(clientId: 'client-x');
      expect(calls[0], {'api_token': 'tok'});
      expect(calls[1], {'api_token': null, 'client_id': 'client-x'});
    });

    test(
      'DEVICE_NOT_REGISTERED maps to DeviceNotRegisteredException',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_channel, (call) async {
              throw PlatformException(code: 'DEVICE_NOT_REGISTERED');
            });
        await expectLater(
          QlipSdk.initialize(clientId: 'client-x'),
          throwsA(isA<DeviceNotRegisteredException>()),
        );
      },
    );

    test('startModel maps DEVICE_NOT_REGISTERED', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            if (call.method == 'startModel') {
              throw PlatformException(code: 'DEVICE_NOT_REGISTERED');
            }
            return null;
          });
      await expectLater(
        QlipSdk.startModel(
          modelType: 'vad',
          modelName: 'vad',
          enginesPath: 'x',
        ),
        throwsA(isA<DeviceNotRegisteredException>()),
      );
    });

    test('deviceRegistration reads the Android development flag', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            return {
              'client_id': 'client-x',
              'device_id': 'dev-1',
              'key_id': 'key-1',
              'platform': 'ANDROID',
              'development': true,
            };
          });
      final reg = await QlipSdk.deviceRegistration(
        clientId: 'client-x',
        development: true,
      );
      expect(reg.platform, 'ANDROID');
      expect(reg.development, isTrue);
    });

    test('deviceRegistration without the flag is not development', () async {
      final reg = await _registration();
      expect(reg.development, isFalse);
    });

    test('deviceRegistration maps its error codes', () async {
      for (final entry in {
        'DEVICE_NOT_SUPPORTED': isA<DeviceNotSupportedException>(),
        'DEVICE_REGISTRATION_REJECTED':
            isA<DeviceRegistrationRejectedException>(),
      }.entries) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(_channel, (call) async {
              throw PlatformException(code: entry.key);
            });
        await expectLater(
          QlipSdk.deviceRegistration(clientId: 'client-x'),
          throwsA(entry.value),
        );
      }
    });
  });
}
