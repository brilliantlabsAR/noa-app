import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/providers/translation_languages_provider.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/services/translation/on_device_translator.dart';

/// Where a Live Translator step translates each sentence: on the phone when
/// both languages are there (free, offline), else the cloud — never the
/// cloud when the step is set to Phone only.
class CaptionTranslationEngine {
  CaptionTranslationEngine(
    this._ref, {
    required this.source,
    required this.target,
    required this.engine,
    required this.programId,
    required this.nodeId,
    required this.onNotice,
  });

  static final _log = Logger('LiveTranslator');

  final Ref _ref;
  final String source;
  final String target;
  final TranslationEngine engine;
  final String programId;
  final String nodeId;

  /// One line for the popup about where it translates.
  final void Function(String? notice) onNotice;

  /// Translate on the phone (set at start, and when a download finishes).
  bool _onPhone = false;

  /// The step ended: a late download result changes nothing.
  bool _closed = false;

  ProviderSubscription<PhoneLanguagesState?>? _languages;

  bool get onPhone => _onPhone;

  bool get _cloudAllowed => engine != TranslationEngine.device;

  OnDeviceTranslator get _phone => _ref.read(onDeviceTranslatorProvider);

  String get _pair => PhoneLanguagesNotifier.key(source, target);

  /// Phone when both languages are ready. Otherwise the shared download
  /// (Android) carries on in the background and the step switches to the
  /// phone the moment it lands; the popup says what happens meanwhile.
  Future<void> choose() async {
    if (engine == TranslationEngine.cloud) {
      return;
    }
    final known = Completer<void>();
    _languages = _ref.container.listen<PhoneLanguagesState?>(
      phoneLanguagesProvider.select((pairs) => pairs[_pair]),
      (_, value) {
        if (value == null || value == PhoneLanguagesState.checking) {
          return;
        }
        _apply(value);
        if (!known.isCompleted) {
          known.complete();
        }
      },
      fireImmediately: true,
    );
    unawaited(
      _ref.read(phoneLanguagesProvider.notifier).ensure(source, target),
    );
    // Wait for the quick check, never for a download.
    await known.future.timeout(const Duration(seconds: 2), onTimeout: () {});
  }

  void _apply(PhoneLanguagesState value) {
    if (_closed) {
      return;
    }
    _log.info('[LiveTranslator] on-phone $_pair: ${value.name}');
    _onPhone = value == PhoneLanguagesState.ready;
    final cloud = _cloudAllowed;
    onNotice(switch (value) {
      PhoneLanguagesState.ready => GuidedUiStrings.liveTranslatorOnPhone,
      PhoneLanguagesState.downloading =>
        cloud
            ? GuidedUiStrings.liveTranslatorDownloading
            : GuidedUiStrings.liveTranslatorDownloadingPhoneOnly,
      PhoneLanguagesState.notDownloaded =>
        cloud
            ? GuidedUiStrings.liveTranslatorAddInSettings
            : GuidedUiStrings.liveTranslatorAddInSettingsPhoneOnly,
      PhoneLanguagesState.noSpace =>
        cloud
            ? GuidedUiStrings.liveTranslatorNoSpace
            : GuidedUiStrings.liveTranslatorNoSpacePhoneOnly,
      PhoneLanguagesState.failed =>
        cloud
            ? GuidedUiStrings.liveTranslatorDownloadFailed
            : GuidedUiStrings.liveTranslatorDownloadFailedPhoneOnly,
      PhoneLanguagesState.needsNewerOs =>
        cloud ? null : GuidedUiStrings.liveTranslatorNeedsNewerIos,
      PhoneLanguagesState.unsupported =>
        cloud ? null : GuidedUiStrings.liveTranslatorPhoneCannot,
      PhoneLanguagesState.checking => null,
    });
  }

  /// One sentence: on the phone when it can, else (Auto, Cloud) the cloud.
  Future<String> translate(String text, int seq) async {
    if (_onPhone) {
      try {
        return await _phone.translate(source, target, text);
      } catch (e) {
        _log.warning('[LiveTranslator] on-phone sentence $seq failed: $e');
        if (!_cloudAllowed) {
          rethrow;
        }
      }
    } else if (!_cloudAllowed) {
      throw StateError('The languages are not on the phone yet.');
    }
    final reply = await _ref
        .read(programsApiRepositoryProvider)
        .translateText(
          programId: programId,
          nodeId: nodeId,
          text: text,
          sourceLanguage: source,
          seq: seq,
        );
    return reply[NodeOutputKeys.translation]?.toString() ?? '';
  }

  Future<void> close() {
    _closed = true;
    _languages?.close();
    return _phone.close();
  }
}
