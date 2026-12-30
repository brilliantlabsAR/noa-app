import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/services/captions/caption_translation_engine.dart';
import 'package:noa/services/translation/on_device_translator.dart';

class _FakePhone extends OnDeviceTranslator {
  _FakePhone(this.state);

  OnDeviceTranslationStatus state;
  final downloaded = Completer<bool>();
  bool translateFails = false;
  int closed = 0;

  @override
  Future<OnDeviceTranslationStatus> status(
    String source,
    String target,
  ) async => state;

  @override
  Future<bool> download(
    String source,
    String target, {
    required bool wifiOnly,
  }) => downloaded.future;

  @override
  Future<String> translate(String source, String target, String text) async {
    if (translateFails) {
      throw StateError('failed');
    }
    return '[$target] $text';
  }

  @override
  Future<void> close() async => closed++;
}

void main() {
  late _FakePhone phone;
  late List<String?> notices;

  CaptionTranslationEngine make(TranslationEngine engine) {
    final container = ProviderContainer(
      overrides: [onDeviceTranslatorProvider.overrideWithValue(phone)],
    );
    addTearDown(container.dispose);
    final provider = Provider(
      (ref) => CaptionTranslationEngine(
        ref,
        source: 'es',
        target: 'en',
        engine: engine,
        programId: 'p',
        nodeId: 'n',
        onNotice: notices.add,
      ),
    );
    return container.read(provider);
  }

  setUp(() {
    notices = [];
  });

  test('installed languages translate on the phone', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.installed);
    final engine = make(TranslationEngine.auto);
    await engine.choose();
    expect(engine.onPhone, isTrue);
    expect(notices.last, GuidedUiStrings.liveTranslatorOnPhone);
    expect(await engine.translate('hola', 1), '[en] hola');
  });

  test('Phone only never falls back to the cloud', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.unsupported);
    final engine = make(TranslationEngine.device);
    await engine.choose();
    expect(notices.last, GuidedUiStrings.liveTranslatorPhoneCannot);
    expect(() => engine.translate('hola', 1), throwsStateError);

    phone = _FakePhone(OnDeviceTranslationStatus.installed)
      ..translateFails = true;
    final failing = make(TranslationEngine.device);
    await failing.choose();
    expect(() => failing.translate('hola', 2), throwsStateError);
  });

  test('a finished download switches to the phone', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final engine = make(TranslationEngine.device);
    await engine.choose();
    expect(notices.last, GuidedUiStrings.liveTranslatorDownloadingPhoneOnly);
    expect(engine.onPhone, isFalse);
    phone.downloaded.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(engine.onPhone, isTrue);
    expect(notices.last, GuidedUiStrings.liveTranslatorOnPhone);
  });

  test('a failed download says so', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final engine = make(TranslationEngine.auto);
    await engine.choose();
    phone.downloaded.complete(false);
    await Future<void>.delayed(Duration.zero);
    expect(engine.onPhone, isFalse);
    expect(notices.last, GuidedUiStrings.liveTranslatorDownloadFailed);
  });

  test('a download that ends after the step changes nothing', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final engine = make(TranslationEngine.auto);
    await engine.choose();
    await engine.close();
    final count = notices.length;
    phone.downloaded.complete(true);
    await Future<void>.delayed(Duration.zero);
    expect(engine.onPhone, isFalse);
    expect(notices.length, count);
    expect(phone.closed, 1);
  });

  test('Cloud never asks the phone', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.installed);
    final engine = make(TranslationEngine.cloud);
    await engine.choose();
    expect(engine.onPhone, isFalse);
    expect(notices, isEmpty);
  });
}
