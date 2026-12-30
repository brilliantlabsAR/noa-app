import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('OfferedVoiceLanguages');

/// Languages whose voice this phone can run.
///
/// iOS runs every voice. On Android each Pocket TTS voice ships only for some
/// SoCs (a Pixel can run English but not German), so each language's voice is
/// checked with the SDK. English is not checked here: the speech tier already
/// gates it.
final offeredVoiceLanguagesProvider = FutureProvider<List<VoiceLanguage>>((
  ref,
) async {
  if (!Platform.isAndroid) {
    return VoiceLanguage.available;
  }
  // One at a time, like the startup probe.
  final checks = <VoiceLanguage, ModelAvailabilityResult?>{};
  for (final language in VoiceLanguage.available) {
    if (language == VoiceLanguage.english) {
      continue;
    }
    try {
      checks[language] = await QlipSdk.checkModelAvailability(
        enginesPath: TtsEngine.forLanguage(language).repo,
      );
    } catch (e) {
      _log.warning('Voice check failed for ${language.ttsToken}: $e');
      checks[language] = null;
    }
  }
  final offered = offeredVoiceLanguages(checks);
  final hidden = VoiceLanguage.available.where((l) => !offered.contains(l));
  if (hidden.isNotEmpty) {
    _log.info(
      'Voices not available on this phone: '
      '${hidden.map((l) => l.ttsToken).join(', ')}',
    );
  }
  return offered;
});

/// The languages to offer, given each language's voice check ([checks]; null
/// when it could not be checked).
///
/// A language is hidden only when the SDK says its voice has no build for
/// this phone. A failed or offline check keeps it, so a bad connection never
/// takes languages away.
List<VoiceLanguage> offeredVoiceLanguages(
  Map<VoiceLanguage, ModelAvailabilityResult?> checks,
) {
  return VoiceLanguage.available.where((language) {
    if (language == VoiceLanguage.english) {
      return true;
    }
    final result = checks[language];
    if (result == null || result.reason == 'network_unreachable') {
      return true;
    }
    return OnDeviceAiCapability.isRunnable(result);
  }).toList();
}
