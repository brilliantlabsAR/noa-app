import 'package:material_ui/material_ui.dart';

/// Repeating two-finger pinch demo for map onboarding overlays.
class CoachPinchHint extends StatefulWidget {
  const CoachPinchHint({super.key, this.pinchTogether = true});

  /// True: fingers squeeze together (zoom out). False: fingers spread (zoom in).
  final bool pinchTogether;

  @override
  State<CoachPinchHint> createState() => _CoachPinchHintState();
}

class _CoachPinchHintState extends State<CoachPinchHint>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const restApart = 34.0;
    const restTogether = 10.0;
    return SizedBox(
      width: 120,
      height: 72,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_controller.value);
          final spread = widget.pinchTogether
              ? restApart - (restApart - restTogether) * t
              : restTogether + (restApart - restTogether) * t;
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(-spread, -6),
                child: const _CoachFingerDot(),
              ),
              Transform.translate(
                offset: Offset(spread, 6),
                child: const _CoachFingerDot(),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CoachFingerDot extends StatelessWidget {
  const _CoachFingerDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.92),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 2,
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 8),
        ],
      ),
    );
  }
}

/// Repeating swipe chevron used by MiniApps and Attributes coaches.
class CoachSwipeTrail extends StatefulWidget {
  const CoachSwipeTrail({super.key, required this.direction});

  final AxisDirection direction;

  @override
  State<CoachSwipeTrail> createState() => _CoachSwipeTrailState();
}

class _CoachSwipeTrailState extends State<CoachSwipeTrail>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final horizontal =
        widget.direction == AxisDirection.left ||
        widget.direction == AxisDirection.right;
    final trailColor = Colors.white.withValues(alpha: 0.85);

    final icon = switch (widget.direction) {
      AxisDirection.left => Icons.chevron_left,
      AxisDirection.right => Icons.chevron_right,
      AxisDirection.up => Icons.keyboard_arrow_up,
      AxisDirection.down => Icons.keyboard_arrow_down,
    };

    return SizedBox(
      height: horizontal ? 22 : 56,
      width: horizontal ? 96 : 28,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_controller.value);
          final shift = (t - 0.5) * 36;
          final offset = horizontal
              ? Offset(
                  widget.direction == AxisDirection.left ? -shift : shift,
                  0,
                )
              : Offset(
                  0,
                  widget.direction == AxisDirection.up ? -shift : shift,
                );
          return Stack(
            alignment: Alignment.center,
            children: [
              Align(
                alignment: Alignment.center,
                child: Container(
                  width: horizontal ? 96 : 2,
                  height: horizontal ? 2 : 44,
                  color: Colors.white.withValues(alpha: 0.35),
                ),
              ),
              Transform.translate(
                offset: offset,
                child: Icon(icon, size: 22, color: trailColor),
              ),
            ],
          );
        },
      ),
    );
  }
}
