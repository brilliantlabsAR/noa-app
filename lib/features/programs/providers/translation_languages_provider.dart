import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/utils/storage_space.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/services/translation/on_device_translator.dart';

/// Whether this phone can translate a language pair by itself.
enum PhoneLanguagesState {
  checking,
  ready,

  /// Android: fetching the language models now.
  downloading,

  /// iPhone: the user has to agree to Apple's download first.
  notDownloaded,
  noSpace,
  failed,
  unsupported,

  /// iPhone before iOS 26.
  needsNewerOs,
}

/// Language pairs ("es|en") and whether they are on this phone. Android
/// downloads a missing pair as soon as a Live Translator step needs it (any
/// network; ~30 MB a language, kept for every later run); iPhone only checks,
/// since iOS downloads through its own sheet ([askToDownload]).
final phoneLanguagesProvider =
    NotifierProvider<PhoneLanguagesNotifier, Map<String, PhoneLanguagesState>>(
      PhoneLanguagesNotifier.new,
    );

class PhoneLanguagesNotifier
    extends Notifier<Map<String, PhoneLanguagesState>> {
  static final _log = Logger('PhoneLanguages');

  /// Free space a download needs: two ~30 MB models and room left over.
  static const int downloadNeedsBytes = 200 * 1024 * 1024;

  final Map<String, Future<PhoneLanguagesState>> _inFlight = {};

  @override
  Map<String, PhoneLanguagesState> build() => const {};

  static String key(String source, String target) => '$source|$target';

  OnDeviceTranslator get _phone => ref.read(onDeviceTranslatorProvider);

  /// Gets the pair ready where no question is needed: Android downloads it,
  /// iPhone only checks. One run per pair at a time; a failed or full-disk
  /// pair is tried again on the next call.
  Future<PhoneLanguagesState> ensure(String source, String target) {
    final pair = key(source, target);
    final known = state[pair];
    if (known == PhoneLanguagesState.ready ||
        known == PhoneLanguagesState.unsupported ||
        known == PhoneLanguagesState.needsNewerOs) {
      return Future.value(known);
    }
    return _inFlight[pair] ??= _ensure(source, target, pair).whenComplete(() {
      // A block: `=> remove(...)` would return this future and wait on itself.
      _inFlight.remove(pair);
    });
  }

  Future<PhoneLanguagesState> _ensure(
    String source,
    String target,
    String pair,
  ) async {
    if (state[pair] == null) {
      _set(pair, PhoneLanguagesState.checking);
    }
    final status = await _phone.status(source, target);
    switch (status) {
      case OnDeviceTranslationStatus.installed:
        return _set(pair, PhoneLanguagesState.ready);
      case OnDeviceTranslationStatus.unsupported:
        return _set(pair, PhoneLanguagesState.unsupported);
      case OnDeviceTranslationStatus.needsNewerOs:
        return _set(pair, PhoneLanguagesState.needsNewerOs);
      case OnDeviceTranslationStatus.downloadable:
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          return _set(pair, PhoneLanguagesState.notDownloaded);
        }
    }
    final free = await StorageSpace.freeBytes();
    if (free != null && free < downloadNeedsBytes) {
      _log.info('[PhoneLanguages] $pair: no room ($free bytes free)');
      return _set(pair, PhoneLanguagesState.noSpace);
    }
    _set(pair, PhoneLanguagesState.downloading);
    _log.info('[PhoneLanguages] $pair: downloading');
    final ok = await _phone.download(source, target, wifiOnly: false);
    _log.info('[PhoneLanguages] $pair: ${ok ? 'ready' : 'download failed'}');
    return _set(
      pair,
      ok ? PhoneLanguagesState.ready : PhoneLanguagesState.failed,
    );
  }

  /// iPhone: Apple's download sheet, after the user tapped Download.
  Future<PhoneLanguagesState> askToDownload(
    String source,
    String target,
  ) async {
    final pair = key(source, target);
    await _phone.requestDownload(source, target);
    final status = await _phone.status(source, target);
    return _set(
      pair,
      status == OnDeviceTranslationStatus.installed
          ? PhoneLanguagesState.ready
          : PhoneLanguagesState.notDownloaded,
    );
  }

  PhoneLanguagesState _set(String pair, PhoneLanguagesState value) {
    if (ref.mounted) {
      state = {...state, pair: value};
    }
    return value;
  }
}

/// The pair a Live Translator step translates, or null when it never uses
/// the phone (Cloud, a language not set, both the same).
({String source, String target})? liveTranslatorPhonePair(
  Map<String, dynamic> config,
  String voiceLanguage,
) {
  if (TranslationEngine.fromValue(config[NodeFieldKeys.engine]) ==
      TranslationEngine.cloud) {
    return null;
  }
  final source = VoiceLanguage.fromCode(
    config[NodeFieldKeys.sourceLanguage]?.toString(),
  )?.whisperCode;
  final stored = config[NodeFieldKeys.targetLanguage]?.toString().trim() ?? '';
  final target =
      VoiceLanguage.fromCode(stored)?.whisperCode ??
      (stored.isEmpty ? voiceLanguage : stored.toLowerCase());
  if (source == null || source == target) {
    return null;
  }
  return (source: source, target: target);
}

/// Android: every Live Translator step that reaches the phone (added in the
/// editor, installed from the Store, copied, built by Noa) starts its
/// languages downloading, so the first run already translates on the phone.
final liveTranslatorPrefetchProvider = Provider<void>((ref) {
  if (defaultTargetPlatform != TargetPlatform.android) {
    return;
  }
  final requested = <String>{};
  ref.listen(programNodesNotifierProvider.select((s) => s.nodesByNodeId), (
    _,
    nodes,
  ) {
    final voice = ref.read(currentVoiceLanguageProvider).whisperCode;
    for (final node in nodes.values) {
      if (node.type != NodeTypeIds.liveTranslator) {
        continue;
      }
      final pair = liveTranslatorPhonePair(_config(node.noaConfig), voice);
      if (pair == null ||
          !requested.add(
            PhoneLanguagesNotifier.key(pair.source, pair.target),
          )) {
        continue;
      }
      unawaited(
        ref
            .read(phoneLanguagesProvider.notifier)
            .ensure(pair.source, pair.target),
      );
    }
  }, fireImmediately: true);
});

Map<String, dynamic> _config(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return const {};
  }
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
  } catch (_) {
    return const {};
  }
}
