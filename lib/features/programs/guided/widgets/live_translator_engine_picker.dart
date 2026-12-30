import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/widgets/sliding_pill_segmented_control.dart';

/// Live Translator "Translate on": Auto / Phone / Cloud, with what the chosen
/// option does on this phone.
class LiveTranslatorEnginePicker extends StatelessWidget {
  const LiveTranslatorEnginePicker({
    super.key,
    required this.engine,
    required this.onChanged,
  });

  final TranslationEngine engine;
  final ValueChanged<TranslationEngine> onChanged;

  String get _hint {
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return switch (engine) {
      TranslationEngine.auto =>
        ios
            ? GuidedUiStrings.liveCaptionsEngineAutoHintIos
            : GuidedUiStrings.liveCaptionsEngineAutoHint,
      TranslationEngine.device =>
        ios
            ? GuidedUiStrings.liveCaptionsEnginePhoneHintIos
            : GuidedUiStrings.liveCaptionsEnginePhoneHint,
      TranslationEngine.cloud => GuidedUiStrings.liveCaptionsEngineCloudHint,
    };
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.body(
      context,
      fontSize: 12,
    ).copyWith(color: AppColors.textSecondary(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          GuidedUiStrings.liveCaptionsEngine,
          style: AppTextStyles.emphasis(context, fontSize: 12),
        ),
        const SizedBox(height: 6),
        SlidingPillSegmentedControl<TranslationEngine>(
          segments: const [
            PillSegment(
              value: TranslationEngine.auto,
              label: GuidedUiStrings.liveCaptionsEngineAuto,
            ),
            PillSegment(
              value: TranslationEngine.device,
              label: GuidedUiStrings.liveCaptionsEnginePhone,
            ),
            PillSegment(
              value: TranslationEngine.cloud,
              label: GuidedUiStrings.liveCaptionsEngineCloud,
            ),
          ],
          selected: engine,
          onSelected: onChanged,
        ),
        const SizedBox(height: 4),
        Text(_hint, style: muted),
      ],
    );
  }
}
