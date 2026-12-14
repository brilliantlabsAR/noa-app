import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/bluetooth/theme/bluetooth_theme.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_hero_icon.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_ui.dart';

/// Visual state for a single setup step row.
enum HaloSetupStepStatus { pending, active, complete, error }

/// Hero icon style for the setup progress block.
enum HaloSetupActivityStyle {
  /// Rotating cloud upload (Lua / software transfer).
  upload,

  /// Subtle pulse — connect, firmware check, model prep.
  working,

  /// Pulsing cloud download (first-launch model fetch).
  download,

  /// Heartbeat pulse for speaker enrollment / voice calibration.
  voice,
}

/// One row in the setup checklist.
class HaloSetupStepItem {
  const HaloSetupStepItem({
    required this.label,
    required this.status,
    this.detail = 'Waiting',
    this.detailProgressLabel,
    this.detailProgressChild,
    this.icon,
    this.rowProgress,
    this.onRetry,
  });

  final String label;
  final HaloSetupStepStatus status;
  final String detail;

  final String? detailProgressLabel;
  final Widget? detailProgressChild;

  final IconData? icon;

  /// 0–1 in-row bar for the active download/load step.
  final double? rowProgress;

  /// Trailing retry when [status] is [HaloSetupStepStatus.error].
  final VoidCallback? onRetry;
}

/// [AnimatedSwitcher] default [Stack] keeps outgoing + incoming children.
/// When copy cycles back to the same string within [duration] (e.g.
/// `Loading…` → `Preparing…` → `Loading…`), both share [ValueKey] text and
/// Flutter asserts duplicate keys. Drop previous children that match the
/// current key.
Widget _haloSetupSwitcherLayout(
  Widget? currentChild,
  List<Widget> previousChildren,
) {
  // Never keep outgoing children that share a key with the incoming widget
  // (Loading… → Preparing… → Loading…). Key equality alone is not enough when
  // AnimatedSwitcher nests KeyedSubtree wrappers — dedupe by key.toString().
  final seen = <String>{};
  final children = <Widget>[];
  void addUnique(Widget? child) {
    if (child == null) {
      return;
    }
    final token = child.key?.toString() ?? '';
    if (token.isNotEmpty && !seen.add(token)) {
      return;
    }
    children.add(child);
  }

  for (final child in previousChildren) {
    addUnique(child);
  }
  addUnique(currentChild);

  return Stack(
    alignment: Alignment.center,
    fit: StackFit.loose,
    children: children,
  );
}

/// Stable setup progress UI — one hero spinner, fixed block heights.
class HaloSetupProgressPanel extends StatelessWidget {
  const HaloSetupProgressPanel({
    super.key,
    required this.title,
    required this.subtitle,
    required this.steps,
    this.progress,
    this.progressLabel,
    this.footer,
    this.showActivity = true,
    this.reserveFooterSlot = false,
    this.activityStyle = HaloSetupActivityStyle.working,
    this.banner,
    this.status,
    this.statusPhase,
    this.statusProgressLabel,
    this.statusProgressChild,
    this.statusIsError = false,
    this.subtitleChild,
    this.stepCountLabel,
    this.showProgressBar = false,
    this.footerMinHeight = HaloSetupUi.footerSlotHeight,
  });

  final String title;
  final String subtitle;
  final List<HaloSetupStepItem> steps;
  final double? progress;
  final String? progressLabel;
  final Widget? footer;
  final bool showActivity;
  final bool reserveFooterSlot;
  final HaloSetupActivityStyle activityStyle;
  final Widget? banner;

  /// Legacy single status string (firmware). Prefer [statusPhase] +
  /// [statusProgressLabel] for model checklist anti-flicker.
  final String? status;
  final String? statusPhase;
  final String? statusProgressLabel;
  final Widget? statusProgressChild;
  final bool statusIsError;

  /// When set, replaces the fixed-height [subtitle] box (no clipping).
  final Widget? subtitleChild;

  /// e.g. `3 of 7 ready`
  final String? stepCountLabel;

  /// Determinate bar under hero % (model checklist).
  final bool showProgressBar;

  /// Footer reserve height. Enrollment uses a compact slot.
  final double footerMinHeight;

  @override
  Widget build(BuildContext context) {
    final clampedProgress = progress?.clamp(0.0, 1.0);
    final allStepsComplete = steps.every(
      (s) => s.status == HaloSetupStepStatus.complete,
    );
    final showCheckmark = allStepsComplete && !showActivity;

    final showFooterSlot = reserveFooterSlot || footer != null;

    final resolvedPhase = statusPhase ?? status;
    final hasStructuredStatus =
        (resolvedPhase != null && resolvedPhase.trim().isNotEmpty) ||
        (statusProgressLabel != null &&
            statusProgressLabel!.trim().isNotEmpty) ||
        statusProgressChild != null;

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: HaloSetupUi.panelMinHeight),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: HaloSetupUi.progressBlockHeight,
            child: _ProgressBlock(
              clampedProgress: clampedProgress,
              progressLabel: progressLabel,
              showActivity: showActivity,
              showCheckmark: showCheckmark,
              activityStyle: activityStyle,
              showProgressBar: showProgressBar,
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              title,
              style: BluetoothTheme.stepTitle(context).copyWith(height: 1.25),
              textAlign: TextAlign.center,
              softWrap: true,
            ),
          ),
          if (stepCountLabel != null && stepCountLabel!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Center(
              child: Text(
                stepCountLabel!,
                style: AppTypography.caption(context).copyWith(
                  color: AppColors.textSecondary(context),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  height: 1.3,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (subtitleChild != null)
            subtitleChild!
          else
            ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: HaloSetupUi.subtitleBlockHeight,
              ),
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  switchInCurve: Curves.easeOut,
                  switchOutCurve: Curves.easeIn,
                  layoutBuilder: _haloSetupSwitcherLayout,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(opacity: animation, child: child);
                  },
                  child: Padding(
                    key: ValueKey('subtitle_$subtitle'),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      subtitle,
                      style: BluetoothTheme.stepBody(context).copyWith(
                        color: AppColors.textSecondary(context),
                        height: 1.4,
                      ),
                      textAlign: TextAlign.center,
                      softWrap: true,
                    ),
                  ),
                ),
              ),
            ),
          if (hasStructuredStatus) ...[
            const SizedBox(height: 6),
            _SplitStatusLine(
              phase: resolvedPhase,
              progressLabel: statusProgressLabel,
              progressChild: statusProgressChild,
              isError: statusIsError,
            ),
          ],
          if (banner != null) ...[
            const SizedBox(height: 8),
            banner!,
            const SizedBox(height: 6),
          ] else ...[
            const SizedBox(height: 10),
          ],
          _SetupStepList(steps: steps),
          // Keep last step row from flush-merging into the outer panel border.
          const SizedBox(height: 10),
          if (showFooterSlot) ...[
            ConstrainedBox(
              constraints: BoxConstraints(minHeight: footerMinHeight),
              child: Align(
                alignment: Alignment.topCenter,
                child: footer ?? const SizedBox.shrink(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SplitStatusLine extends StatelessWidget {
  const _SplitStatusLine({
    required this.phase,
    required this.progressLabel,
    required this.progressChild,
    required this.isError,
  });

  final String? phase;
  final String? progressLabel;
  final Widget? progressChild;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final color = isError ? AppColors.accent : AppColors.primary;
    final phaseStyle = AppTypography.bodySmall(context)
        .copyWith(color: color, fontWeight: FontWeight.w600, height: 1.35);
    final pctStyle = AppTypography.statLabel(context).copyWith(
      color: color,
      fontSize: AppTypography.bodySmallSize,
      height: 1.35,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          if (phase != null && phase!.trim().isNotEmpty)
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: _haloSetupSwitcherLayout,
              transitionBuilder: (child, animation) {
                return FadeTransition(opacity: animation, child: child);
              },
              child: Text(
                phase!,
                key: ValueKey('phase_$phase'),
                textAlign: TextAlign.center,
                style: phaseStyle,
                softWrap: true,
              ),
            ),
          if (progressLabel != null && progressLabel!.trim().isNotEmpty)
            Text(
              progressLabel!,
              textAlign: TextAlign.center,
              style: pctStyle,
              softWrap: true,
            ),
          ?progressChild,
        ],
      ),
    );
  }
}

class _ProgressBlock extends StatelessWidget {
  const _ProgressBlock({
    required this.clampedProgress,
    required this.progressLabel,
    required this.showActivity,
    required this.showCheckmark,
    required this.activityStyle,
    required this.showProgressBar,
  });

  final double? clampedProgress;
  final String? progressLabel;
  final bool showActivity;
  final bool showCheckmark;
  final HaloSetupActivityStyle activityStyle;
  final bool showProgressBar;

  @override
  Widget build(BuildContext context) {
    if (showActivity) {
      final hasDeterminateProgress = clampedProgress != null;

      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          HaloSetupHeroIcon(
            style: activityStyle,
            diameter: hasDeterminateProgress ? 52 : 64,
          ),
          if (hasDeterminateProgress) ...[
            const SizedBox(height: 4),
            Text(
              '${(clampedProgress! * 100).round()}%',
              style: AppTypography.statLabel(context).copyWith(
                fontSize: 20,
                color: AppColors.primary,
                height: 1.15,
                letterSpacing: 0.6,
              ),
            ),
            if (showProgressBar) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(end: clampedProgress!),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOut,
                  builder: (context, value, _) {
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: value,
                        minHeight: 4,
                        backgroundColor: AppColors.primary.withValues(
                          alpha: 0.12,
                        ),
                        color: AppColors.primary,
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ],
      );
    }

    if (showCheckmark) {
      return const Center(
        child: HaloSetupHeroIcon(complete: true, diameter: 64),
      );
    }

    return const SizedBox.shrink();
  }
}

class _SetupStepList extends StatelessWidget {
  const _SetupStepList({required this.steps});

  final List<HaloSetupStepItem> steps;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(12);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: ClipRRect(
        borderRadius: radius,
        child: Column(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              _SetupStepRow(
                key: ValueKey('setup_step_${i}_${steps[i].label}'),
                item: steps[i],
              ),
              if (i < steps.length - 1)
                Divider(
                  height: 1,
                  color: Theme.of(context).colorScheme.outline
                      .withValues(alpha: 0.2),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SetupStepRow extends StatelessWidget {
  const _SetupStepRow({super.key, required this.item});

  final HaloSetupStepItem item;

  @override
  Widget build(BuildContext context) {
    final isActive = item.status == HaloSetupStepStatus.active;
    final rowProgress = item.rowProgress?.clamp(0.0, 1.0);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      color: isActive
          ? AppColors.primary.withValues(alpha: 0.06)
          : Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: HaloSetupUi.stepRowHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _StepIndicator(status: item.status),
              const SizedBox(width: 10),
              if (item.icon != null) ...[
                Icon(
                  item.icon,
                  size: 18,
                  color: _labelColor(context, item.status).withValues(
                    alpha: item.status == HaloSetupStepStatus.pending
                        ? 0.55
                        : 0.9,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style: AppTypography.body(
                        context,
                        fontSize: AppTypography.bodySmallSize,
                        fontWeight: isActive
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: _labelColor(context, item.status),
                      ).copyWith(height: 1.3),
                      softWrap: true,
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 150),
                          layoutBuilder: _haloSetupSwitcherLayout,
                          child: Text(
                            item.detail,
                            // Include label — many rows share "Loading…" and
                            // cycling Loading→Preparing→Loading must not leave
                            // two same-key children in the switcher Stack.
                            key: ValueKey(
                              '${item.label}|${item.detail}|${item.status.name}',
                            ),
                            style: AppTypography.caption(context).copyWith(
                              color: AppColors.textSecondary(context),
                              height: 1.35,
                            ),
                            softWrap: true,
                          ),
                        ),
                        if (item.detailProgressLabel != null &&
                            item.detailProgressLabel!.isNotEmpty)
                          Text(
                            item.detailProgressLabel!,
                            style: AppTypography.statLabel(context).copyWith(
                              fontSize: AppTypography.captionSize,
                              color: AppColors.primary,
                              height: 1.35,
                            ),
                            softWrap: true,
                          ),
                        ?item.detailProgressChild,
                      ],
                    ),
                    if (isActive && rowProgress != null && rowProgress > 0) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: rowProgress,
                          minHeight: 3,
                          backgroundColor: AppColors.primary.withValues(
                            alpha: 0.1,
                          ),
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.status == HaloSetupStepStatus.error &&
                  item.onRetry != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Retry',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 36,
                    minHeight: 36,
                  ),
                  onPressed: item.onRetry,
                  icon: Icon(
                    Icons.refresh_rounded,
                    size: 20,
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Color _labelColor(BuildContext context, HaloSetupStepStatus status) {
    switch (status) {
      case HaloSetupStepStatus.complete:
        return Colors.green.shade700;
      case HaloSetupStepStatus.error:
        return Theme.of(context).colorScheme.error;
      case HaloSetupStepStatus.active:
        return AppColors.primary;
      case HaloSetupStepStatus.pending:
        return AppColors.textSecondary(context);
    }
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.status});

  final HaloSetupStepStatus status;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case HaloSetupStepStatus.active:
        return const _PulsingStepDot();
      case HaloSetupStepStatus.complete:
        return const Icon(Icons.check_circle, size: 20, color: Colors.green);
      case HaloSetupStepStatus.error:
        return Icon(
          Icons.error_outline,
          size: 20,
          color: Theme.of(context).colorScheme.error,
        );
      case HaloSetupStepStatus.pending:
        return Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: AppColors.textSecondary(context).withValues(alpha: 0.4),
              width: 2,
            ),
          ),
        );
    }
  }
}

class _PulsingStepDot extends StatefulWidget {
  const _PulsingStepDot();

  @override
  State<_PulsingStepDot> createState() => _PulsingStepDotState();
}

class _PulsingStepDotState extends State<_PulsingStepDot>
    with SingleTickerProviderStateMixin {
  static const Duration _pulseDuration = Duration(milliseconds: 1400);

  late final AnimationController _pulseController;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      duration: _pulseDuration,
      vsync: this,
    )..repeat(reverse: true);
    _pulse = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final glowSpread = _pulse.value * 2.5;
        final glowAlpha = 0.22 + (_pulse.value - 0.88) * 1.2;

        return Transform.scale(
          scale: _pulse.value,
          child: Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary,
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: glowAlpha),
                  blurRadius: 6 + _pulse.value * 6,
                  spreadRadius: glowSpread,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
