import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Animated thinking/loading dots shown while waiting for a server response.
///
/// Two visual variants:
///   - [ThinkingDotsVariant.dark]  → dark pill background (combat HUD, waiting card)
///   - [ThinkingDotsVariant.light] → settings/island bubble backdrop (Genesis, home)
///
/// Both cycle 1 → 3 dots every 500 ms with smooth [AnimatedContainer].
class ThinkingDots extends StatefulWidget {
  /// Controls the background and dot colour palette.
  final ThinkingDotsVariant variant;

  /// Where the dot pill sits inside the row (chat uses [Alignment.centerLeft]).
  final AlignmentGeometry contentAlignment;

  const ThinkingDots({
    super.key,
    this.variant = ThinkingDotsVariant.dark,
    this.contentAlignment = Alignment.center,
  });

  @override
  State<ThinkingDots> createState() => _ThinkingDotsState();
}

enum ThinkingDotsVariant { dark, light }

class _ThinkingDotsState extends State<ThinkingDots> {
  int _dotCount = 1;
  StreamSubscription<int>? _sub;

  @override
  void initState() {
    super.initState();
    _sub =
        Stream.periodic(
          const Duration(milliseconds: 500),
          (i) => (i % 3) + 1,
        ).listen((count) {
          if (mounted) {
            setState(() => _dotCount = count);
          }
        });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDarkVariant = widget.variant == ThinkingDotsVariant.dark;

    final bg = isDarkVariant
        ? Colors.black.withValues(alpha: 0.65)
        : AppColors.overlayBubbleSurface(context);

    final activeDot = isDarkVariant
        ? Colors.white
        : AppColors.islandTextPrimary(context);
    final inactiveDot = isDarkVariant
        ? Colors.white.withValues(alpha: 0.30)
        : AppColors.islandTextSecondary(context);

    final dotSize = isDarkVariant ? 8.0 : 9.0;
    final inactiveSize = isDarkVariant ? 6.0 : 6.0;

    return Align(
      alignment: widget.contentAlignment,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: isDarkVariant
              ? null
              : const Border(
                  bottom: BorderSide(color: Colors.black, width: 3),
                  right: BorderSide(color: Colors.black, width: 3),
                ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(3, (i) {
            final active = i < _dotCount;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: active ? dotSize : inactiveSize,
              height: active ? dotSize : inactiveSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active ? activeDot : inactiveDot,
              ),
            );
          }),
        ),
      ),
    );
  }
}
