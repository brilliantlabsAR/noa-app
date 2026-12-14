import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';

/// A PvP answer-window countdown: a label, `m:ss` and a draining bar.
///
/// Ticks itself once a second from [clock] (server-corrected), so hosts only
/// rebuild when the clock itself changes. Shows [InteractionConstants
/// .pvpClockTimesUp] at zero. Used over the quiz question (the player on the
/// clock) and on waiting cards (the player who finished), in the overlay and
/// on the friend profile card.
class PvpAnswerClockView extends StatefulWidget {
  const PvpAnswerClockView({
    super.key,
    required this.clock,
    required this.label,
    required this.labelStyle,
    required this.timeStyle,
    this.barHeight = 6,
    this.color = AppColors.primary,
    this.onExpired,
  });

  final PvpAnswerClock clock;

  /// "Rex is answering" / "Clock's ticking".
  final String label;
  final TextStyle labelStyle;
  final TextStyle timeStyle;
  final double barHeight;
  final Color color;

  /// Fired once when the display reaches zero.
  final VoidCallback? onExpired;

  @override
  State<PvpAnswerClockView> createState() => _PvpAnswerClockViewState();
}

class _PvpAnswerClockViewState extends State<PvpAnswerClockView> {
  Timer? _ticker;
  int _seconds = 0;
  bool _expiredReported = false;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(PvpAnswerClockView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clock.deadline != widget.clock.deadline ||
        oldWidget.clock.forUserId != widget.clock.forUserId) {
      _expiredReported = false;
      _restart();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _restart() {
    _ticker?.cancel();
    _seconds = widget.clock.secondsRemaining();
    if (_seconds == 0) {
      _reportExpired();
      return;
    }
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final next = widget.clock.secondsRemaining();
    if (next == _seconds) {
      return;
    }
    setState(() => _seconds = next);
    if (next == 0) {
      _ticker?.cancel();
      _ticker = null;
      _reportExpired();
    }
  }

  void _reportExpired() {
    if (_expiredReported) {
      return;
    }
    _expiredReported = true;
    final cb = widget.onExpired;
    if (cb != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => cb());
    }
  }

  @override
  Widget build(BuildContext context) {
    final expired = _seconds == 0;
    final fraction = widget.clock.windowSeconds == 0
        ? 0.0
        : (_seconds / widget.clock.windowSeconds).clamp(0.0, 1.0);
    final color = expired ? AppColors.accent : widget.color;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          expired ? InteractionConstants.pvpClockTimesUp : widget.label,
          style: widget.labelStyle,
        ),
        const SizedBox(height: 4),
        Text(
          PvpAnswerClock.format(_seconds),
          style: widget.timeStyle.copyWith(color: color),
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: widget.barHeight,
            backgroundColor: color.withValues(alpha: 0.18),
            color: color,
          ),
        ),
      ],
    );
  }
}
