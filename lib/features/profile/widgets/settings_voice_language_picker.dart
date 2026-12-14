import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/profile/widgets/settings_expandable_radio_picker.dart';
import 'package:noa/providers/agent_speaking_provider.dart';

/// On-device voice / Whisper language picker for Settings.
class SettingsVoiceLanguagePicker extends ConsumerWidget {
  const SettingsVoiceLanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLang = ref.watch(currentVoiceLanguageProvider);
    final isSpeaking = ref.watch(agentSpeakingProvider);
    final ttsPhase = ref.watch(
      modelRegistryProvider.select((s) => s[ModelId.tts]?.phase),
    );
    final ttsReloading = ttsPhase == ModelPhase.loading;
    final disabled = isSpeaking || ttsReloading;

    final choices = VoiceLanguage.available
        .map(
          (lang) =>
              SettingsRadioChoice(id: lang.ttsToken, label: lang.displayName),
        )
        .toList();

    return SettingsExpandableRadioPicker(
      title: 'LANGUAGE',
      selectedLabel: currentLang.displayName,
      selectedId: currentLang.ttsToken,
      choices: choices,
      isSaving: disabled,
      selectionNote: disabled
          ? (isSpeaking
                ? 'Unavailable while the assistant is speaking.'
                : 'Applying language change…')
          : 'Speech recognition and voice output use this language.',
      onSelected: (choice) async {
        final lang = VoiceLanguage.fromTtsToken(choice.id);
        if (lang == null || lang == currentLang) {
          return;
        }
        await ref.read(currentVoiceLanguageProvider.notifier).select(lang);
      },
    );
  }
}
