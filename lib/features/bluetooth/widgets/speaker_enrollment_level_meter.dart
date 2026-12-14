import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Noa-styled live voice level orb for speaker enrollment.
///
/// [voiceLevel] is 0..1 smoothed mic energy. When [complete] is true, shows a
/// check instead of the live pulse (brief success flash between takes).
class SpeakerEnrollmentLevelMeter extends StatefulWidget {
  const SpeakerEnrollmentLevelMeter({
    super.key,
    this.voiceLevel = 0,
    this.complete = false,
    this.errorTint = false,
    this.promptToSpeak = false,
    this.diameter = 120,
  });

  final double voiceLevel;
  final bool complete;
  final bool errorTint;

  /// Stronger idle pulse + mic icon while waiting for the user to speak.
  final bool promptToSpeak;
  final double diameter;

  @override
  State<SpeakerEnrollmentLevelMeter> createState() =>
      _SpeakerEnrollmentLevelMeterState();
}

class _SpeakerEnrollmentLevelMeterState
    extends State<SpeakerEnrollmentLevelMeter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _idlePulse;

  @override
  void initState() {
    super.initState();
    _idlePulse = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _idlePulse.dispose();
    super.dispose();
  }

  Color _accent(BuildContext context) {
    if (widget.complete) {
      return Colors.green.shade600;
    }
    if (widget.errorTint) {
      return AppColors.accent;
    }
    return AppColors.primary;
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    final level = widget.voiceLevel.clamp(0.0, 1.0);
    final iconSize = widget.diameter * 0.36;
    final prompt = widget.promptToSpeak && !widget.complete;

    return AnimatedBuilder(
      animation: _idlePulse,
      builder: (context, child) {
        // Speak-now: stronger breathe. Starting/idle: quieter so wait ≠ act.
        final idle = prompt
            ? 0.94 + (_idlePulse.value * 0.08)
            : 0.98 + (_idlePulse.value * 0.02);
        // Aggressive swell with voice; soft breathe when silent.
        final energyScale = widget.complete ? 1.0 : idle + (level * 0.28);
        final glow = widget.complete
            ? 0.0
            : (2.0 + level * 14.0) *
                  (prompt ? 0.75 : 0.45) *
                  (0.55 + _idlePulse.value * 0.2);
        final alphaCore = widget.complete
            ? 0.30
            : (0.22 + level * 0.35 + (prompt ? 0.06 : 0.0)).clamp(0.18, 0.55);

        final IconData icon;
        if (widget.complete) {
          icon = Icons.check_rounded;
        } else if (prompt) {
          icon = Icons.mic_rounded;
        } else {
          icon = Icons.graphic_eq_rounded;
        }

        return Transform.scale(
          scale: energyScale,
          child: Container(
            width: widget.diameter,
            height: widget.diameter,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  accent.withValues(alpha: alphaCore),
                  accent.withValues(alpha: 0.06),
                ],
              ),
              border: Border.all(
                color: accent.withValues(
                  alpha: widget.complete
                      ? 0.65
                      : (prompt ? 0.55 : 0.40) + level * 0.45,
                ),
                width: 2.5 + (level * 1.5),
              ),
              boxShadow: [
                BoxShadow(
                  color: accent.withValues(alpha: 0.22 + level * 0.35),
                  blurRadius: 12 + glow,
                  spreadRadius: math.max(0, glow * 0.35),
                ),
              ],
            ),
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: Icon(
                  icon,
                  key: ValueKey('${widget.complete}_$prompt'),
                  size: iconSize,
                  color: accent,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
