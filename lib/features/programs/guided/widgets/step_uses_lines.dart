import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/services/step_flow_links.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// One thing a step takes from an earlier step, e.g. a photo from step 1.
class StepUse {
  const StepUse({required this.kind, required this.fromStep});

  final StepDataKind kind;

  /// Step number as shown in the list (starts at 1).
  final int fromStep;

  /// Uses for every step in [ordered] (run order), keyed by step id.
  static Map<String, List<StepUse>> forSteps(List<SimpleNode> ordered) {
    final numberOf = {
      for (var i = 0; i < ordered.length; i++) ordered[i].id: i + 1,
    };
    return StepFlowLinks.build(ordered).map(
      (id, links) => MapEntry(id, [
        for (final link in links)
          StepUse(kind: link.kind, fromStep: numberOf[link.fromId]!),
      ]),
    );
  }
}

/// "Photo from step 1" under a step's name in the editor list.
class StepUsesLines extends StatelessWidget {
  const StepUsesLines({super.key, required this.uses});

  final List<StepUse> uses;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 2,
      children: [
        for (final use in uses)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icon(use.kind), size: 14, color: AppColors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  GuidedUiStrings.stepUsesFrom(_label(use.kind), use.fromStep),
                  style: AppTextStyles.secondary(context),
                ),
              ),
            ],
          ),
      ],
    );
  }

  static IconData _icon(StepDataKind kind) => switch (kind) {
    StepDataKind.image => Icons.photo_outlined,
    StepDataKind.audio => Icons.graphic_eq_rounded,
    StepDataKind.text => Icons.notes_rounded,
  };

  static String _label(StepDataKind kind) => switch (kind) {
    StepDataKind.image => GuidedUiStrings.stepUsesImage,
    StepDataKind.audio => GuidedUiStrings.stepUsesAudio,
    StepDataKind.text => GuidedUiStrings.stepUsesText,
  };
}
