import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/providers/translation_languages_provider.dart';
import 'package:noa/services/translation/on_device_translator.dart';

class _FakePhone extends OnDeviceTranslator {
  _FakePhone(this.state);

  OnDeviceTranslationStatus state;
  final downloaded = Completer<bool>();
  final wifiOnly = <bool>[];
  int askedApple = 0;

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
  }) {
    this.wifiOnly.add(wifiOnly);
    return downloaded.future;
  }

  @override
  Future<bool> requestDownload(String source, String target) async {
    askedApple++;
    state = OnDeviceTranslationStatus.installed;
    return true;
  }
}

void main() {
  late _FakePhone phone;

  ProviderContainer make() {
    final container = ProviderContainer(
      overrides: [onDeviceTranslatorProvider.overrideWithValue(phone)],
    );
    addTearDown(container.dispose);
    return container;
  }

  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('Android downloads once, on any network, and then is ready', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final container = make();
    final languages = container.read(phoneLanguagesProvider.notifier);
    final first = languages.ensure('es', 'en');
    final second = languages.ensure('es', 'en');
    await Future<void>.delayed(Duration.zero);
    expect(
      container.read(phoneLanguagesProvider)['es|en'],
      PhoneLanguagesState.downloading,
    );
    phone.downloaded.complete(true);
    expect(await first, PhoneLanguagesState.ready);
    expect(await second, PhoneLanguagesState.ready);
    expect(phone.wifiOnly, [false]);
  });

  test('iPhone never downloads by itself; Download asks Apple', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final languages = make().read(phoneLanguagesProvider.notifier);
    expect(
      await languages.ensure('es', 'en'),
      PhoneLanguagesState.notDownloaded,
    );
    expect(phone.wifiOnly, isEmpty);
    expect(
      await languages.askToDownload('es', 'en'),
      PhoneLanguagesState.ready,
    );
    expect(phone.askedApple, 1);
  });

  test('an older iPhone reads as needing an update', () async {
    phone = _FakePhone(OnDeviceTranslationStatus.needsNewerOs);
    final languages = make().read(phoneLanguagesProvider.notifier);
    expect(
      await languages.ensure('es', 'en'),
      PhoneLanguagesState.needsNewerOs,
    );
  });

  test('a failed download is tried again on the next call', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    phone = _FakePhone(OnDeviceTranslationStatus.downloadable);
    final languages = make().read(phoneLanguagesProvider.notifier);
    phone.downloaded.complete(false);
    expect(await languages.ensure('es', 'en'), PhoneLanguagesState.failed);
    phone.state = OnDeviceTranslationStatus.installed;
    expect(await languages.ensure('es', 'en'), PhoneLanguagesState.ready);
  });

  group('which steps use the phone', () {
    test('both languages set and different', () {
      expect(
        liveTranslatorPhonePair({
          'sourceLanguage': 'ES',
          'targetLanguage': 'en',
        }, 'fr'),
        (source: 'es', target: 'en'),
      );
    });

    test('no target: the user voice language', () {
      expect(liveTranslatorPhonePair({'sourceLanguage': 'ja'}, 'en'), (
        source: 'ja',
        target: 'en',
      ));
    });

    test('an older stored Cloud engine still tries the phone first', () {
      expect(
        liveTranslatorPhonePair({
          'sourceLanguage': 'es',
          'targetLanguage': 'en',
          'engine': 'cloud',
        }, 'en'),
        (source: 'es', target: 'en'),
      );
    });

    test('no source, an unknown source or the same language: none', () {
      expect(liveTranslatorPhonePair({'targetLanguage': 'en'}, 'en'), isNull);
      expect(liveTranslatorPhonePair({'sourceLanguage': 'ar'}, 'en'), isNull);
      expect(liveTranslatorPhonePair({'sourceLanguage': 'en'}, 'en'), isNull);
    });
  });
}
