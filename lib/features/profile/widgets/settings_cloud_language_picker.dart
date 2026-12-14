import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/profile/providers/cloud_languages_provider.dart';
import 'package:noa/features/profile/widgets/settings_expandable_radio_picker.dart';
import 'package:noa/providers/agent_speaking_provider.dart';

/// Cloud speech (hybrid) language picker for Settings: the languages the
/// agent can both transcribe and speak. Its voice follows the language.
class SettingsCloudLanguagePicker extends ConsumerWidget {
  const SettingsCloudLanguagePicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final languages = ref.watch(cloudLanguagesProvider);
    final profileCode = ref.watch(
      appStateManagerProvider.select((s) => s.currentUser?.languageCode),
    );
    final currentCode = profileCode?.split(RegExp('[-_]')).first ?? 'en';
    final isSpeaking = ref.watch(agentSpeakingProvider);

    final list = languages.value ?? const <CloudLanguage>[];
    final current = list.where((l) => l.code == currentCode).firstOrNull;

    return SettingsExpandableRadioPicker(
      title: 'LANGUAGE',
      selectedLabel:
          current?.name ??
          (currentCode == 'en' ? 'English' : currentCode.toUpperCase()),
      selectedId: currentCode,
      choices: [
        for (final lang in list)
          SettingsRadioChoice(id: lang.code, label: lang.name),
      ],
      isLoading: languages.isLoading,
      isSaving: isSpeaking,
      emptyMessage: 'Connect to Noa to see the languages.',
      selectionNote: isSpeaking
          ? 'Unavailable while the assistant is speaking.'
          : 'Noa listens and speaks in this language.',
      onSelected: (choice) async {
        if (choice.id == currentCode) {
          return;
        }
        await ref
            .read(appStateManagerProvider.notifier)
            .updateLanguageCode(choice.id);
      },
    );
  }
}
