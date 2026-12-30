import 'package:material_ui/material_ui.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/ui/widgets/pixel_dropdown.dart';

/// A speech language for Live Captions / Live Translator, from the languages
/// the phone's speech-to-text knows. [withAuto] adds "Same as my voice
/// language"; a null or unknown [value] shows [hint].
class LiveCaptionsLanguagePicker extends StatelessWidget {
  const LiveCaptionsLanguagePicker({
    super.key,
    required this.value,
    required this.withAuto,
    required this.onChanged,
    this.hint,
  });

  final String? value;
  final bool withAuto;
  final String? hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final items = [
      if (withAuto)
        const RetroDropdownItem(
          value: 'auto',
          label: GuidedUiStrings.liveCaptionsAuto,
        ),
      for (final language in VoiceLanguage.available)
        RetroDropdownItem(
          value: language.whisperCode,
          label: language.displayName,
        ),
    ];
    final selected = items.any((i) => i.value == value) ? value : null;
    return RetroDropdown<String>(
      value: selected,
      items: items,
      hintText: hint,
      onChanged: (v) {
        if (v != null) {
          onChanged(v);
        }
      },
    );
  }
}
