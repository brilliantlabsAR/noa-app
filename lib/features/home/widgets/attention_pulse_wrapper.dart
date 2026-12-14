import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';

class AttentionPulseWrapper extends ConsumerWidget {
  final Widget child;

  const AttentionPulseWrapper({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attentionToken = ref.watch(notificationStackAttentionProvider);

    // No pulse → return directly
    if (attentionToken == 0) {
      return child;
    }

    return TweenAnimationBuilder<double>(
      key: ValueKey<int>(attentionToken),

      tween: Tween<double>(begin: 0, end: 1),

      duration: const Duration(milliseconds: 900),

      curve: Curves.easeOutCubic,

      builder: (context, t, animatedChild) {
        // Triangle wave: 0 → 1 → 0
        final pulse = t < 0.5 ? (t * 2) : ((1 - t) * 2);

        final scale = 1.0 + (0.025 * pulse);
        final glowOpacity = 0.55 * pulse;
        final glowBlur = 22.0 * pulse;

        return Transform.scale(
          scale: scale,

          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),

              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFFC107).withValues(alpha: glowOpacity),

                  blurRadius: glowBlur,
                  spreadRadius: 1.0 * pulse,
                ),
              ],
            ),

            child: animatedChild!,
          ),
        );
      },

      child: child,
    );
  }
}
