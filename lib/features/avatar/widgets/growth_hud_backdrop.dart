import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';

/// Frosted map blur + dim behind the Growth HUD (Attributes).
class GrowthHudBackdrop extends StatelessWidget {
  const GrowthHudBackdrop({
    super.key,
    required this.visible,
    required this.onDismiss,
  });

  final bool visible;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !visible,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onDismiss,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: visible ? 1.0 : 0.0),
            duration: GrowthHudLayoutConstants.openAnimationDuration,
            curve: visible ? Curves.easeOutCubic : Curves.easeInCubic,
            builder: (context, t, _) {
              if (t < 0.01) {
                return const SizedBox.shrink();
              }
              final sigma = GrowthHudLayoutConstants.backdropBlurSigma * t;
              return BackdropFilter(
                filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: ColoredBox(
                  color: GrowthHudLayoutConstants.backdropDimColor.withValues(
                    alpha: GrowthHudLayoutConstants.backdropDimOpacity * t,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
