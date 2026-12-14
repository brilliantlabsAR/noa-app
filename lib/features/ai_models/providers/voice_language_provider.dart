import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// Tracks the selected on-device TTS / Whisper language (default: English).
class VoiceLanguageNotifier extends Notifier<VoiceLanguage> {
  @override
  VoiceLanguage build() {
    return VoiceLanguage.fromSaved(UserPrefs().onDeviceTtsLanguage);
  }

  Future<void> select(VoiceLanguage language) async {
    state = language;
    await UserPrefs().saveOnDeviceTtsLanguage(language.ttsToken);
    // Memory tags run for English only: tell the agent at once whether Noa's
    // replies still get tag IDs (`nlp_batch`), before the voice model switch
    // below (it can take a while).
    ref.read(liveKitControllerProvider.notifier).syncGlinerelBatchAttribute();
    await ref.read(modelRegistryProvider.notifier).setTtsLanguage(language);
    _syncProfileLanguage(language);
  }

  /// The agent starts each session in the profile's language (the token's
  /// `language_tag`), so keep it in step with the on-device one. Saving
  /// reconnects the session, deferred while a conversation is under way.
  void _syncProfileLanguage(VoiceLanguage language) {
    final appState = ref.read(appStateManagerProvider.notifier);
    final profileCode = ref
        .read(appStateManagerProvider)
        .currentUser
        ?.languageCode;
    final profilePrimary = profileCode?.split(RegExp('[-_]')).first;
    if (profilePrimary == language.whisperCode) {
      return;
    }
    unawaited(appState.updateLanguageCode(language.whisperCode));
  }
}

final currentVoiceLanguageProvider =
    NotifierProvider<VoiceLanguageNotifier, VoiceLanguage>(
      VoiceLanguageNotifier.new,
    );
