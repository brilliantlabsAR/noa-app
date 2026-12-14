import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/constants/settings_ui_constants.dart';
import 'package:noa/features/profile/theme/settings_theme.dart';
import 'package:noa/features/profile/widgets/settings_cloud_language_picker.dart';
import 'package:noa/features/profile/widgets/settings_voice_language_picker.dart';
import 'package:noa/features/profile/widgets/settings_subsection_header.dart';
import 'package:noa/features/profile/widgets/settings_voice_provider_key_section.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/widgets/collapsible_container.dart';

/// Agent, locked voice, and Realtime Voice API key.
class SettingsVoiceConversationSection extends ConsumerWidget {
  const SettingsVoiceConversationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // On-device languages for fullOnDevice; the agent's cloud languages
    // otherwise.
    // A realtime key: the model's own languages and voice, not on-device.
    // Watched, so saving or clearing the key updates this section.
    ref.watch(savedRealtimeVoiceKeyKindProvider);
    final fullOnDevice =
        VoiceSessionMode.resolve(
          realtimeAgent: byokRealtimeKeySaved(ref.read),
        ) ==
        VoiceSessionMode.fullOnDevice;

    return CollapsibleContainer(
      title: SettingsUiConstants.voiceConversationTitle,
      initiallyExpanded: false,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Voice assistant mode is set by your Realtime Voice API key: '
            'no key uses hosted Noa Classic; an OpenAI or Gemini key routes '
            'to the matching realtime assistant.',
            style: SettingsTheme.caption(context),
          ),
          const SizedBox(height: 12),
          if (fullOnDevice)
            const SettingsVoiceLanguagePicker()
          else
            const SettingsCloudLanguagePicker(),
          SettingsTheme.sectionDivider(context),
          const SettingsSubsectionHeader(
            title: 'REALTIME VOICE API KEY',
            subtitle:
                'Optional OpenAI or Gemini key — routes to realtime assistant',
          ),
          const SettingsVoiceProviderKeySection(),
        ],
      ),
    );
  }
}
