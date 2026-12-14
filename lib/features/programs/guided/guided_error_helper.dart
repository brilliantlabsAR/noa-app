import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/theme/simple_program_theme.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/guided/services/node_validation_service.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// A non-technical error sheet shown when a user taps the `!` badge on a node.
///
/// Displays plain-English guidance and an actionable hint for each validation
/// error.  Never shows raw internal field names or technical error strings.
class GuidedErrorHelper extends StatelessWidget {
  final SimpleNode node;

  const GuidedErrorHelper({super.key, required this.node});

  static Future<void> show(BuildContext context, SimpleNode node) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GuidedErrorHelper(node: node),
    );
  }

  @override
  Widget build(BuildContext context) {
    final guidance = NodeValidationService.getGuidance(node);
    final bg = ProgramTheme.editorSheetBg(context);
    final border = ProgramTheme.editorPanelBorder(context);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: border, width: 1.5)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 4),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: ProgramTheme.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: ProgramTheme.error,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        GuidedUiStrings.errorHelperTitle,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: ProgramTheme.error,
                        ),
                      ),
                      Text(
                        guidance.isEmpty
                            ? GuidedUiStrings.errorHelperFallbackSubtitle
                            : GuidedUiStrings.errorHelperItemCount(
                                guidance.length,
                              ),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTextStyles.secondaryColor(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Guidance items
          if (guidance.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                GuidedUiStrings.errorHelperFallbackBody,
                style: AppTextStyles.body(context),
              ),
            )
          else
            ...guidance.asMap().entries.map(
              (entry) =>
                  _GuidanceItem(
                        guidance: entry.value,
                        isLast: entry.key == guidance.length - 1,
                      )
                      .animate()
                      .fadeIn(delay: (entry.key * 60).ms)
                      .slideY(
                        begin: 0.15,
                        end: 0,
                        curve: Curves.easeOutCubic,
                        delay: (entry.key * 60).ms,
                      ),
            ),

          // CTA button
          Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              20 + MediaQuery.of(context).padding.bottom,
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: SimpleProgramTheme.editorAccent(context),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  GuidedUiStrings.errorHelperGotIt,
                  style: AppTextStyles.emphasis(context),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuidanceItem extends StatelessWidget {
  final NodeErrorGuidance guidance;
  final bool isLast;

  const _GuidanceItem({required this.guidance, required this.isLast});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
      decoration: isLast
          ? null
          : BoxDecoration(
              border: Border(
                bottom: BorderSide(color: Colors.grey.withValues(alpha: 0.15)),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The plain-English "what is wrong"
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.circle, size: 6, color: ProgramTheme.error),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  guidance.humanMessage,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          // Actionable hint in a subtle chip
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: SimpleProgramTheme.editorAccent(context)
                    .withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: SimpleProgramTheme.editorAccent(context)
                      .withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 12,
                    color: SimpleProgramTheme.editorAccent(context),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      guidance.actionableHint,
                      style: SimpleProgramTheme.errorHintChip(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
