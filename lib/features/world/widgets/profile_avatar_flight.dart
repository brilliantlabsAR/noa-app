import 'package:material_ui/material_ui.dart';

/// The profile card's avatar in flight between the map face it was opened
/// from ([from]) and its slot in the card ([to]), both in the card's own
/// coordinates. Forward it grows into the card; reversed it lands back on
/// the map face. Drawn only while [animation] is running: at rest the card
/// shows its own avatar.
class ProfileAvatarFlight extends StatelessWidget {
  const ProfileAvatarFlight({
    super.key,
    required this.animation,
    required this.from,
    required this.to,
    required this.child,
  });

  final Animation<double> animation;
  final Rect from;
  final Rect to;

  /// The avatar at its card size; scaled down to the flight box.
  final Widget child;

  /// One curve both ways, so closing retraces the opening path.
  static const Curve curve = Curves.easeInOutCubic;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: IgnorePointer(
        child: FittedBox(fit: BoxFit.contain, child: child),
      ),
      builder: (context, child) {
        if (animation.isCompleted) {
          return const SizedBox.shrink();
        }
        final rect = Rect.lerp(from, to, curve.transform(animation.value))!;
        return Positioned.fromRect(rect: rect, child: child!);
      },
    );
  }
}
