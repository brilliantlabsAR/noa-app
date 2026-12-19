import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/constants/quick_build_strings.dart';
import 'package:noa/features/programs/theme/program_theme.dart';

/// "STEP 1 / 4" line and the question under it.
class QuickStepHeading extends StatelessWidget {
  const QuickStepHeading({
    super.key,
    required this.step,
    required this.total,
    required this.title,
    this.hint,
  });

  final int step;
  final int total;
  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${QuickBuildStrings.stepOf} $step / $total',
          style: ProgramTheme.metaLabel(context).copyWith(
            fontWeight: FontWeight.bold,
            color: AppColors.primary,
            letterSpacing: 1.1,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: ProgramTheme.sheetTitle(
            context,
          ).copyWith(fontSize: AppConstants.getResponsiveFontSize(16, context)),
        ),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(
            hint!,
            style: ProgramTheme.sheetSubtitle(context)
                .copyWith(fontSize: AppConstants.getBodySize(context)),
          ),
        ],
        const SizedBox(height: 16),
      ],
    );
  }
}

/// One tappable choice: icon, label and a short line on what it does.
class QuickOptionTile extends StatelessWidget {
  const QuickOptionTile({
    super.key,
    required this.icon,
    required this.label,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.multiSelect = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final bool selected;
  final VoidCallback onTap;

  /// Shows a check box instead of a radio mark.
  final bool multiSelect;

  @override
  Widget build(BuildContext context) {
    final mark = multiSelect
        ? (selected ? Icons.check_box : Icons.check_box_outline_blank)
        : (selected ? Icons.radio_button_checked : Icons.radio_button_off);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: selected
                  ? AppColors.primary.withValues(alpha: 0.12)
                  : ProgramTheme.insetSurface(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? AppColors.primary
                    : AppColors.primary.withValues(alpha: 0.2),
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: AppColors.primary, size: 26),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: ProgramTheme.chipLabel(context, selected: true)
                            .copyWith(
                              fontSize: 13,
                              color: ProgramTheme.textPrimary(context),
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: ProgramTheme.sheetSubtitle(context)
                            .copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  mark,
                  color: selected
                      ? AppColors.primary
                      : ProgramTheme.textSecondary(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Plain-words summary of a Quick app before it is made.
class QuickReadyCard extends StatelessWidget {
  const QuickReadyCard({
    super.key,
    required this.input,
    required this.task,
    required this.output,
  });

  final String input;
  final String task;
  final String output;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: ProgramTheme.insetSurface(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          _row(context, QuickBuildStrings.readyIn, input),
          _row(context, QuickBuildStrings.readyDoes, task),
          _row(context, QuickBuildStrings.readyOut, output, last: true),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String tag,
    String value, {
    bool last = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              tag,
              style: ProgramTheme.metaLabel(context).copyWith(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
                letterSpacing: 1.1,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: ProgramTheme.chipLabel(context).copyWith(
                fontSize: 13,
                color: ProgramTheme.textPrimary(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
