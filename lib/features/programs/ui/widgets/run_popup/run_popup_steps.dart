import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_text_styles.dart';
import 'package:noa/features/programs/simple/utils/node_result_preview.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_step_parts.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_step_result.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';

/// Live step list — a compact form of the guided editor's step rows (same
/// icon square, same running blue / done green / failed red).
///
/// A plain column: the popup owns the one scroll view, and the active step is
/// kept visible through it. A finished step with a result gets a chevron that
/// opens a small result box; one step is open at a time.
class RunPopupSteps extends StatefulWidget {
  const RunPopupSteps({
    super.key,
    required this.steps,
    this.results = const {},
  });

  final List<RunStepView> steps;

  /// This run's step results by node id.
  final Map<String, dynamic> results;

  @override
  State<RunPopupSteps> createState() => _RunPopupStepsState();
}

class _RunPopupStepsState extends State<RunPopupSteps> {
  final _rowKeys = <String, GlobalKey>{};
  String? _openNodeId;

  static const _expandDuration = Duration(milliseconds: 250);

  bool _canOpen(RunStepView step) =>
      step.state == RunStepState.done && widget.results[step.nodeId] != null;

  void _toggle(String nodeId) {
    HapticFeedback.selectionClick();
    final opening = _openNodeId != nodeId;
    setState(() => _openNodeId = opening ? nodeId : null);
    if (opening) {
      // After the box has grown, bring it into view.
      Future.delayed(_expandDuration, () => _reveal(nodeId));
    }
  }

  void _reveal(String nodeId) {
    final ctx = _rowKeys[nodeId]?.currentContext;
    if (!mounted || ctx == null) {
      return;
    }
    Scrollable.ensureVisible(
      ctx,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void didUpdateWidget(RunPopupSteps oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Run again (or a result that went away) closes the open box.
    final open = _openNodeId;
    if (open != null) {
      final step = widget.steps.where((s) => s.nodeId == open).firstOrNull;
      if (step == null || !_canOpen(step)) {
        _openNodeId = null;
      }
    }
    final running =
        _firstIn(widget.steps, RunStepState.running) ??
        _firstIn(widget.steps, RunStepState.failed);
    final wasRunning =
        _firstIn(oldWidget.steps, RunStepState.running) ??
        _firstIn(oldWidget.steps, RunStepState.failed);
    if (running != null && running != wasRunning) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _follow(running));
    }
  }

  static String? _firstIn(List<RunStepView> steps, RunStepState state) {
    for (final s in steps) {
      if (s.state == state) {
        return s.nodeId;
      }
    }
    return null;
  }

  /// Keeps the active step in view on long programs.
  void _follow(String nodeId) {
    final ctx = _rowKeys[nodeId]?.currentContext;
    if (!mounted || ctx == null) {
      return;
    }
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.5,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.steps.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'This mini-app has no steps yet.',
          style: AppTextStyles.secondary(context)
              .copyWith(color: ProgramTheme.textSecondary(context)),
          textAlign: TextAlign.center,
        ),
      );
    }
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var index = 0; index < widget.steps.length; index++)
          _buildStep(widget.steps[index], reduceMotion)
              .animate()
              .fadeIn(
                delay: Duration(milliseconds: 40 * index.clamp(0, 8)),
                duration: 220.ms,
              )
              .slideY(begin: 0.15, end: 0, curve: Curves.easeOutCubic),
      ],
    );
  }

  Widget _buildStep(RunStepView step, bool reduceMotion) {
    final canOpen = _canOpen(step);
    final open = canOpen && _openNodeId == step.nodeId;
    return Column(
      key: _rowKeys.putIfAbsent(step.nodeId, GlobalKey.new),
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepRow(
          step: step,
          canOpen: canOpen,
          open: open,
          onToggle: canOpen ? () => _toggle(step.nodeId) : null,
        ),
        AnimatedSize(
          duration: reduceMotion ? Duration.zero : _expandDuration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: open
              ? RunPopupStepResult(
                  preview: NodeResultPreview.from(widget.results[step.nodeId]),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.canOpen,
    required this.open,
    required this.onToggle,
  });

  final RunStepView step;
  final bool canOpen;
  final bool open;
  final VoidCallback? onToggle;

  static const double _square = 32;

  Color _squareColor(BuildContext context) {
    return switch (step.state) {
      RunStepState.running => ProgramTheme.fabPlay,
      RunStepState.done => ProgramTheme.success,
      RunStepState.failed => ProgramTheme.errorIcon,
      RunStepState.waiting || RunStepState.notReached =>
        ProgramTheme.labelMuted(context).withValues(alpha: 0.35),
    };
  }

  @override
  Widget build(BuildContext context) {
    final dimmed = step.state == RunStepState.notReached;
    final labelColor = step.state == RunStepState.failed
        ? ProgramTheme.errorIcon
        : ProgramTheme.textPrimary(context);

    Widget icon = Icon(step.icon, color: Colors.white, size: 16);
    if (step.state == RunStepState.running) {
      // Own layer: the shimmer is a shader, and Impeller cannot fold the
      // row's fade (AnimatedOpacity below) into it — without the boundary it
      // logs a validation error every frame while the step runs.
      icon = RepaintBoundary(
        child: icon
            .animate(onPlay: (c) => c.repeat())
            .shimmer(
              duration: 1000.ms,
              color: Colors.white.withValues(alpha: 0.4),
            ),
      );
    }

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: dimmed ? 0.45 : 1,
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              AnimatedContainer(
                duration: 300.ms,
                curve: Curves.easeOutCubic,
                width: _square,
                height: _square,
                decoration: BoxDecoration(
                  color: _squareColor(context),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: icon,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      step.label,
                      style: AppTextStyles.emphasis(
                        context,
                        fontSize: 13,
                      ).copyWith(color: labelColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (step.activity != null)
                      Text(
                        step.activity!,
                        style: AppTextStyles.caption(context)
                            .copyWith(color: ProgramTheme.fabPlay),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RunStepTrailing(state: step.state),
              RunStepChevron(visible: canOpen, open: open),
            ],
          ),
        ),
      ),
    );
  }
}
