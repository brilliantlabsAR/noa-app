import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/theme/program_theme.dart';
import 'package:noa/features/programs/ui/widgets/program_author_artwork.dart';

/// Popup artwork: the Hero the Library card flies into, a slow breathing
/// glow while the run is live, and a one-shot pixel burst on success.
class RunPopupArtwork extends StatelessWidget {
  const RunPopupArtwork({
    super.key,
    required this.program,
    required this.size,
    required this.heroTag,
    required this.live,
    required this.succeeded,
  });

  final Program? program;
  final double size;
  final Object? heroTag;
  final bool live;
  final bool succeeded;

  @override
  Widget build(BuildContext context) {
    final program = this.program;
    Widget art = SizedBox(
      width: size,
      height: size,
      child: program == null
          ? const SizedBox.shrink()
          : ProgramAuthorArtwork(
              program: program,
              size: size,
              useRoundedClip: false,
            ),
    );
    final tag = heroTag;
    if (tag != null) {
      art = Hero(tag: tag, child: art);
    }

    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (live && !reduceMotion) {
      art = art
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .scaleXY(
            begin: 1,
            end: 1.04,
            duration: 1200.ms,
            curve: Curves.easeInOutSine,
          );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          if (live) _Glow(size: size, animate: !reduceMotion),
          art,
          if (succeeded && !reduceMotion) _PixelBurst(radius: size * 0.72),
        ],
      ),
    );
  }
}

/// Soft running-blue halo behind the artwork, breathing with it.
class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.animate});

  final double size;
  final bool animate;

  static const double _alpha = 0.45;

  Widget _glow(double alpha) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: ProgramTheme.fabPlay.withValues(alpha: alpha),
            blurRadius: 22,
            spreadRadius: 2,
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!animate) {
      return _glow(_alpha);
    }
    // Breathe the shadow's colour, not an opacity layer: Impeller cannot
    // fade a blurred shadow and logs a validation error on every frame.
    return _glow(_alpha)
        .animate(onPlay: (c) => c.repeat(reverse: true))
        .custom(
          begin: 0.35,
          end: 1,
          duration: 1200.ms,
          curve: Curves.easeInOutSine,
          builder: (context, value, _) => _glow(_alpha * value),
        );
  }
}

/// Ten pixel squares flying out and fading — plays once when shown.
class _PixelBurst extends StatelessWidget {
  const _PixelBurst({required this.radius});

  final double radius;

  static const int _count = 10;
  static const double _pixel = 5;

  @override
  Widget build(BuildContext context) {
    final colors = [
      ProgramTheme.success,
      ProgramTheme.fabPlay,
      AppColors.primary,
    ];
    return IgnorePointer(
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          for (var i = 0; i < _count; i++)
            Container(
                  width: _pixel,
                  height: _pixel,
                  color: colors[i % colors.length],
                )
                .animate(delay: (i * 12).ms)
                .move(
                  begin: Offset.zero,
                  end: Offset(
                    math.cos(2 * math.pi * i / _count) * radius,
                    math.sin(2 * math.pi * i / _count) * radius,
                  ),
                  duration: 520.ms,
                  curve: Curves.easeOutCubic,
                )
                .fadeOut(delay: 220.ms, duration: 300.ms),
        ],
      ),
    );
  }
}
