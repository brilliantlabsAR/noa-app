import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';

/// The Library / Store switch gives a short bounce each time [bump] goes up
/// (an installed app has just landed in Library).
class LibraryTabBounce extends StatelessWidget {
  const LibraryTabBounce({super.key, required this.bump, required this.child});

  final int bump;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (bump == 0) {
      return child;
    }
    return child
        .animate(key: ValueKey(bump))
        .scaleXY(begin: 1, end: 1.06, duration: 140.ms, curve: Curves.easeOut)
        .then()
        .scaleXY(
          begin: 1,
          end: 1 / 1.06,
          duration: 260.ms,
          curve: Curves.easeOutBack,
        );
  }
}

/// Points out an app that just arrived in Library: a soft blue glow that
/// breathes twice, with a light sweep across the card.
class NewAppGlow extends StatelessWidget {
  const NewAppGlow({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final glow = AppColors.primary.withValues(alpha: 0.45);
    return child
        .animate()
        .boxShadow(
          begin: const BoxShadow(color: Colors.transparent, blurRadius: 0),
          end: BoxShadow(color: glow, blurRadius: 16, spreadRadius: 1),
          borderRadius: BorderRadius.circular(14),
          duration: 520.ms,
          curve: Curves.easeOut,
        )
        .shimmer(
          delay: 120.ms,
          duration: 900.ms,
          color: Colors.white.withValues(alpha: 0.6),
        )
        .then(delay: 200.ms)
        .boxShadow(
          begin: BoxShadow(color: glow, blurRadius: 16, spreadRadius: 1),
          end: const BoxShadow(color: Colors.transparent, blurRadius: 0),
          borderRadius: BorderRadius.circular(14),
          duration: 900.ms,
          curve: Curves.easeInOut,
        );
  }
}
