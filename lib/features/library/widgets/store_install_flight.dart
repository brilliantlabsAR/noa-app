import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Flies a copy of an installed store card into the Library tab: it lifts,
/// arcs up to the tab, shrinks into it and fades, so the app is seen moving
/// into the user's library.
abstract final class StoreInstallFlight {
  static const Duration duration = Duration(milliseconds: 760);

  /// Runs the flight in the root overlay from [from] to the centre of [to]
  /// (both in global coordinates) and completes when it lands. Skipped, and
  /// completes at once, when the system asks for reduced motion.
  static Future<void> fly({
    required BuildContext context,
    required Rect from,
    required Rect to,
    required Widget card,
  }) {
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      return Future.value();
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) {
      return Future.value();
    }
    final landed = Completer<void>();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        from: from,
        to: to,
        card: card,
        onLanded: () {
          entry.remove();
          if (!landed.isCompleted) {
            landed.complete();
          }
        },
      ),
    );
    overlay.insert(entry);
    return landed.future;
  }
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.from,
    required this.to,
    required this.card,
    required this.onLanded,
  });

  final Rect from;
  final Rect to;
  final Widget card;
  final VoidCallback onLanded;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: StoreInstallFlight.duration,
  );

  // The card lifts toward the viewer first (0-18%), then travels.
  late final Animation<double> _lift = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.18, curve: Curves.easeOutCubic),
  );
  late final Animation<double> _travel = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.1, 1, curve: Curves.easeInOutCubic),
  );
  late final Animation<double> _fade = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.82, 1, curve: Curves.easeIn),
  );

  @override
  void initState() {
    super.initState();
    _controller.forward().whenComplete(widget.onLanded);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// A point on the arc: start, a control point above both ends, target.
  Offset _pathAt(double t) {
    final start = widget.from.center;
    final end = widget.to.center;
    final control = Offset(
      start.dx + (end.dx - start.dx) * 0.25,
      math.min(start.dy, end.dy) - 80,
    );
    final u = 1 - t;
    return start * (u * u) + control * (2 * u * t) + end * (t * t);
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.from.size;
    // Lands at the tab's height.
    final endScale = (widget.to.height / size.height).clamp(0.2, 1.0);
    // Its own full-screen stack, so the moving card can be positioned.
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                final t = _travel.value;
                final center = _pathAt(t);
                final lift = _lift.value;
                final scale =
                    (1 + 0.05 * lift) *
                    (1 - (1 - endScale) * Curves.easeIn.transform(t));
                // A slight tilt mid-flight, level again on arrival.
                final tilt = math.sin(t * math.pi) * -0.07;
                return Positioned(
                  left: center.dx - size.width / 2,
                  top: center.dy - size.height / 2,
                  width: size.width,
                  height: size.height,
                  child: Opacity(
                    opacity: 1 - _fade.value,
                    child: Transform.rotate(
                      angle: tilt,
                      child: Transform.scale(
                        scale: scale,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: 0.10 + 0.14 * lift * (1 - t),
                                ),
                                blurRadius: 8 + 18 * lift * (1 - t),
                                offset: Offset(0, 4 + 8 * lift * (1 - t)),
                              ),
                            ],
                          ),
                          child: child,
                        ),
                      ),
                    ),
                  ),
                );
              },
              child: Material(
                type: MaterialType.transparency,
                child: widget.card,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
