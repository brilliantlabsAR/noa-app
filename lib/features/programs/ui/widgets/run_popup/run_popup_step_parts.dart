import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';

// Small trailing parts of a run popup step row.

class RunStepTrailing extends StatelessWidget {
  const RunStepTrailing({super.key, required this.state});

  final RunStepState state;

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (state) {
      // AnimatedSwitcher matches the outermost key.
      RunStepState.done => KeyedSubtree(
        key: const ValueKey('done'),
        child:
            const Icon(
              Icons.check_rounded,
              color: ProgramTheme.success,
              size: 18,
            ).animate().scale(
              begin: const Offset(0.4, 0.4),
              end: const Offset(1, 1),
              duration: 260.ms,
              curve: Curves.easeOutBack,
            ),
      ),
      RunStepState.failed => const Icon(
        Icons.error_outline_rounded,
        key: ValueKey('failed'),
        color: ProgramTheme.errorIcon,
        size: 18,
      ),
      RunStepState.running => const RunStepRunningDots(
        key: ValueKey('running'),
      ),
      RunStepState.waiting || RunStepState.notReached => const SizedBox(
        key: ValueKey('idle'),
        width: 18,
      ),
    };
    return SizedBox(
      width: 24,
      child: AnimatedSwitcher(duration: 200.ms, child: child),
    );
  }
}

/// Three pixel dots ticking in sequence.
class RunStepRunningDots extends StatelessWidget {
  const RunStepRunningDots({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
                width: 4,
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 1),
                color: ProgramTheme.fabPlay,
              )
              .animate(onPlay: (c) => c.repeat())
              .fade(begin: 0.25, end: 1, delay: (i * 160).ms, duration: 480.ms)
              .then()
              .fade(begin: 1, end: 0.25, duration: 480.ms),
      ],
    );
  }
}

/// Fades in once a step has a result; turns when its box opens.
class RunStepChevron extends StatelessWidget {
  const RunStepChevron({super.key, required this.visible, required this.open});

  final bool visible;
  final bool open;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: visible ? 1 : 0,
      child: AnimatedRotation(
        turns: open ? 0.5 : 0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        child: Icon(
          Icons.expand_more_rounded,
          size: 20,
          color: ProgramTheme.textSecondary(context),
        ),
      ),
    );
  }
}
