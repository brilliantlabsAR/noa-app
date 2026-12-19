import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/library/theme/library_theme.dart';
import 'package:noa/features/programs/providers/store_install_provider.dart';
import 'package:noa/features/programs/ui/widgets/program_grid_card.dart';

/// Lays a store card's install progress over it: a soft wash, a bar along
/// the bottom that fills by real stage, the stage name, and a check that pops
/// in when the app is in the library. Nothing shows when not installing.
class StoreInstallProgress extends ConsumerWidget {
  const StoreInstallProgress({
    super.key,
    required this.storeProgramId,
    required this.child,
  });

  final String storeProgramId;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(
      storeInstallProvider.select((m) => m[storeProgramId]),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        // The card's face only, not its darker bottom edge.
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: ProgramMiniAppGridLayout.rowFaceHeight,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: stage == null
                  ? const SizedBox.shrink()
                  : _ProgressFace(
                      key: const ValueKey('installing'),
                      stage: stage,
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProgressFace extends StatelessWidget {
  const _ProgressFace({super.key, required this.stage});

  final StoreInstallStage stage;

  static const double _radius = 14;
  static const double _barHeight = 4;

  /// While the server copies, the bar creeps toward its stage mark, so it
  /// keeps moving without claiming more than is known; later stages land fast.
  Duration get _fillTime => switch (stage) {
    StoreInstallStage.adding => const Duration(milliseconds: 1800),
    StoreInstallStage.fetchingSteps => const Duration(milliseconds: 420),
    StoreInstallStage.done => const Duration(milliseconds: 260),
  };

  @override
  Widget build(BuildContext context) {
    final done = stage == StoreInstallStage.done;
    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: Stack(
        children: [
          Positioned.fill(
            child: ColoredBox(color: Colors.white.withValues(alpha: 0.55)),
          ),
          // Stage name, or the check once it is in.
          Positioned(
            right: 10,
            top: 0,
            bottom: _barHeight + 2,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: done
                    ? const _DoneCheck(key: ValueKey('done'))
                    : _StageLabel(key: ValueKey(stage), text: stage.label),
              ),
            ),
          ),
          Positioned(
            left: 10,
            right: 10,
            bottom: 7,
            height: _barHeight,
            child: TweenAnimationBuilder<double>(
              // Starts empty; later stages animate on from the current fill.
              tween: Tween(begin: 0, end: stage.progress),
              duration: _fillTime,
              curve: stage == StoreInstallStage.adding
                  ? Curves.easeOutCubic
                  : Curves.easeOut,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(_barHeight),
                child: LinearProgressIndicator(
                  value: value,
                  minHeight: _barHeight,
                  color: AppColors.primary,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StageLabel extends StatelessWidget {
  const _StageLabel({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: LibraryTheme.gridCardMeta(context)
            .copyWith(color: AppColors.primary, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DoneCheck extends StatelessWidget {
  const _DoneCheck({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
    ).animate().scale(
      begin: const Offset(0.4, 0.4),
      end: const Offset(1, 1),
      duration: 360.ms,
      curve: Curves.easeOutBack,
    );
  }
}
