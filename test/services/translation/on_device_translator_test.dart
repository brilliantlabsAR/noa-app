import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/translation/on_device_translator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('xyz.brilliant.noa/on_device_translation');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) reply) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return reply(call);
        });
  }

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('maps the native status and passes the pair', () async {
    answer((call) => 'installed');
    final status = await OnDeviceTranslator().status('es', 'en');
    expect(status, OnDeviceTranslationStatus.installed);
    expect(calls.single.arguments, {'source': 'es', 'target': 'en'});

    answer((call) => 'downloadable');
    expect(
      await OnDeviceTranslator().status('es', 'fr'),
      OnDeviceTranslationStatus.downloadable,
    );
  });

  test('a missing bridge or error reads as unsupported', () async {
    answer((call) => throw PlatformException(code: 'boom'));
    expect(
      await OnDeviceTranslator().status('es', 'en'),
      OnDeviceTranslationStatus.unsupported,
    );
    answer((call) => 'something new');
    expect(
      await OnDeviceTranslator().status('es', 'en'),
      OnDeviceTranslationStatus.unsupported,
    );
  });

  test('download sends wifiOnly and reads false on failure', () async {
    answer((call) => true);
    expect(
      await OnDeviceTranslator().download('es', 'en', wifiOnly: true),
      isTrue,
    );
    expect((calls.single.arguments as Map)['wifiOnly'], isTrue);
    answer((call) => throw PlatformException(code: 'offline'));
    expect(
      await OnDeviceTranslator().download('es', 'en', wifiOnly: false),
      isFalse,
    );
  });

  test('translate returns the text and lets failures through', () async {
    answer((call) => 'hello');
    expect(await OnDeviceTranslator().translate('es', 'en', 'hola'), 'hello');
    expect((calls.single.arguments as Map)['text'], 'hola');
    answer((call) => throw PlatformException(code: 'translate_failed'));
    expect(
      () => OnDeviceTranslator().translate('es', 'en', 'hola'),
      throwsA(isA<PlatformException>()),
    );
  });
}
