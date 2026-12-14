import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/onboarding/providers/getting_started_provider.dart';
import 'package:noa/features/onboarding/widgets/getting_started_sheet.dart';
import 'package:noa/widgets/global/home_action_capsule.dart';

/// "Getting started 2/6" on Home, left of the 👾 / 🛠️ capsule. Opens the
/// checklist. Shows only while something is left and the bar is free.
class GettingStartedChip extends ConsumerWidget {
  const GettingStartedChip({super.key, required this.onHome});

  final bool onHome;

  static const double height = 40;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      gettingStartedProvider.select(
        (s) => s.showOnHome ? (done: s.doneCount, total: s.total) : null,
      ),
    );
    final hidden = HomeActionCapsule.hiddenFor(context, ref);
    final Widget content;
    if (!onHome || hidden || progress == null) {
      content = const SizedBox.shrink(key: ValueKey('chip_hidden'));
    } else {
      content = _Chip(
        key: const ValueKey('chip'),
        done: progress.done,
        total: progress.total,
        onTap: () {
          HapticFeedback.selectionClick();
          showGettingStartedSheet(context);
        },
      );
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: content,
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    super.key,
    required this.done,
    required this.total,
    required this.onTap,
  });

  final int done;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final edge = AppColors.textPrimaryLight.withValues(alpha: 0.1);
    return Semantics(
      button: true,
      label: 'Getting started, $done of $total done',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: GettingStartedChip.height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: AppColors.surfaceCardLight.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(GettingStartedChip.height / 2),
            border: Border.all(color: edge),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$done/$total',
                style: AppTypography.statLabel(
                  context,
                  fontSize: 12,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Getting started',
                style: AppTypography.bodySmall(
                  context,
                  fontSize: 12,
                  color: AppColors.textPrimaryLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
