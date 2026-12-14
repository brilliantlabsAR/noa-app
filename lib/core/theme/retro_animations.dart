import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

/// Custom curve that creates stepped/pixelated animation effect
/// matching the retro 8-bit aesthetic
class RetroStepCurve extends Curve {
  final int steps;

  const RetroStepCurve({this.steps = 8});

  @override
  double transform(double t) {
    final step = (t * steps).floor();
    return step / steps;
  }
}

/// Retro animation styles that can be applied to widgets
enum RetroAnimationStyle {
  pixelPop, // Scale from 0 with stepped curve
  glitch, // Shimmer + shake effect
  slidePixel, // Slide with pixel steps
  typewriter, // Text appears char by char
  dialUp, // Old internet loading style
  fadePixel, // Fade with stepped opacity
  bounce8Bit, // Bouncy with pixel steps
  crtBoot, // CRT monitor boot sequence
  fluorescent, // Fluorescent light flicker
  phosphorGlow, // CRT phosphor glow effect
  scanline, // TV scanline effect
  staticNoise, // Digital static/noise
  pixelDissolve, // Pixelates out then back in
  digitalGlitch, // RGB split with pixelation
}

/// Extension to easily apply retro animations to any widget
extension RetroAnimations on Widget {
  /// Apply a retro animation style to the widget
  Widget retro(
    RetroAnimationStyle style, {
    Duration? duration,
    Duration? delay,
    bool autoPlay = true,
  }) {
    final effectDuration = duration ?? 400.ms;
    final effectDelay = delay ?? Duration.zero;

    switch (style) {
      case RetroAnimationStyle.pixelPop:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .scale(
              begin: const Offset(0, 0),
              end: const Offset(1, 1),
              duration: effectDuration,
              curve: const RetroStepCurve(steps: 8),
            )
            .then()
            .shake(hz: 2, duration: 100.ms, offset: const Offset(2, 0));

      case RetroAnimationStyle.glitch:
        return animate(
              autoPlay: autoPlay,
              delay: effectDelay,
              onPlay: (controller) => controller.repeat(),
            )
            .shimmer(
              duration: 2.seconds,
              color: Colors.cyan.withValues(alpha: 0.3),
            )
            .shake(
              hz: 8,
              offset: const Offset(2, 0),
              duration: 100.ms,
              delay: 1.8.seconds,
            );

      case RetroAnimationStyle.slidePixel:
        return animate(autoPlay: autoPlay, delay: effectDelay).slideX(
          begin: -1,
          end: 0,
          duration: effectDuration,
          curve: const RetroStepCurve(steps: 12),
        );

      case RetroAnimationStyle.fadePixel:
        return animate(autoPlay: autoPlay, delay: effectDelay).fade(
          begin: 0,
          end: 1,
          duration: effectDuration,
          curve: const RetroStepCurve(steps: 6),
        );

      case RetroAnimationStyle.bounce8Bit:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .slideY(
              begin: -0.5,
              end: 0,
              duration: effectDuration,
              curve: const RetroStepCurve(steps: 8),
            )
            .then()
            .slideY(
              begin: 0,
              end: 0.1,
              duration: 150.ms,
              curve: const RetroStepCurve(steps: 4),
            )
            .then()
            .slideY(
              begin: 0.1,
              end: 0,
              duration: 150.ms,
              curve: const RetroStepCurve(steps: 4),
            );

      case RetroAnimationStyle.typewriter:
        // This needs special handling for text widgets
        return animate(autoPlay: autoPlay, delay: effectDelay).custom(
          duration: effectDuration,
          builder: (context, value, child) {
            if (child is Text) {
              final text = child.data ?? '';
              final charCount = (text.length * value).floor();
              return Text(text.substring(0, charCount), style: child.style);
            }
            return child;
          },
        );

      case RetroAnimationStyle.crtBoot:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .custom(
              duration: 800.ms,
              builder: (context, value, child) {
                // CRT monitor warming up flicker pattern
                final flicker = [
                  0.0,
                  0.3,
                  0.0,
                  0.6,
                  0.2,
                  1.0,
                  0.4,
                  1.0,
                  0.8,
                  1.0,
                  1.0,
                ];
                final index = (value * flicker.length).floor().clamp(
                  0,
                  flicker.length - 1,
                );
                return Opacity(opacity: flicker[index], child: child);
              },
            )
            .then()
            .shimmer(
              duration: 1.5.seconds,
              color: Colors.green.withValues(alpha: 0.2),
            );

      case RetroAnimationStyle.fluorescent:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .custom(
              duration: 400.ms,
              builder: (context, value, child) {
                // Fluorescent light flicker pattern
                if (value < 0.2) return const SizedBox.shrink();
                if (value < 0.3) return Opacity(opacity: 0.3, child: child);
                if (value < 0.4) return const SizedBox.shrink();
                if (value < 0.5) return Opacity(opacity: 0.6, child: child);
                if (value < 0.6) return Opacity(opacity: 0.2, child: child);
                if (value < 0.7) return Opacity(opacity: 0.8, child: child);
                if (value < 0.8) return Opacity(opacity: 0.4, child: child);
                return child;
              },
            )
            .then()
            .shake(hz: 60, offset: const Offset(0.5, 0), duration: 50.ms);

      case RetroAnimationStyle.phosphorGlow:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .fade(begin: 0, end: 1, duration: 100.ms, curve: Curves.linear)
            .then()
            .custom(
              duration: 300.ms,
              builder: (context, value, child) {
                // Phosphor burn-in effect
                return Container(
                  decoration: BoxDecoration(
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF00FF00)
                            .withValues(alpha: value * 0.3),
                        blurRadius: 20 * value,
                        spreadRadius: 5 * value,
                      ),
                    ],
                  ),
                  child: child,
                );
              },
            );

      case RetroAnimationStyle.scanline:
        return animate(
          autoPlay: autoPlay,
          delay: effectDelay,
          onPlay: (controller) => controller.repeat(),
        ).custom(
          duration: 3.seconds,
          builder: (context, value, child) {
            // Moving scanline effect without problematic RepaintBoundary
            return Stack(
              children: [
                child,
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ScanlinePainter(position: value),
                    ),
                  ),
                ),
              ],
            );
          },
        );

      case RetroAnimationStyle.staticNoise:
        return animate(autoPlay: autoPlay, delay: effectDelay).custom(
          duration: 200.ms,
          builder: (context, value, child) {
            return Stack(
              children: [
                if (value > 0.5) child,
                if (value <= 0.5)
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _StaticNoisePainter(intensity: 1 - value * 2),
                    ),
                  ),
              ],
            );
          },
        );

      case RetroAnimationStyle.pixelDissolve:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .custom(
              duration: effectDuration,
              builder: (context, value, child) {
                // Simplified pixelation effect using only opacity for safety
                double opacity;
                if (value < 0.3) {
                  // Fade out phase
                  opacity = 1.0 - (value / 0.3);
                } else if (value < 0.7) {
                  // Hold phase with reduced opacity
                  opacity = 0.3;
                } else {
                  // Fade in phase
                  opacity = 0.3 + (value - 0.7) / 0.3 * 0.7;
                }

                return Opacity(opacity: opacity.clamp(0.0, 1.0), child: child);
              },
            )
            .then()
            .shake(hz: 4, duration: 50.ms, offset: const Offset(1, 0));

      case RetroAnimationStyle.digitalGlitch:
        return animate(autoPlay: autoPlay, delay: effectDelay)
            .custom(
              duration: effectDuration,
              builder: (context, value, child) {
                // RGB channel split effect
                return Stack(
                  children: [
                    // Red channel
                    if (value > 0.2 && value < 0.8)
                      Transform.translate(
                        offset: Offset(2 * (value - 0.5).abs(), 0),
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.matrix([
                            1,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0.5,
                            0,
                          ]),
                          child: child,
                        ),
                      ),
                    // Green channel (main)
                    Opacity(
                      opacity: value < 0.1 || value > 0.9 ? 1.0 : 0.8,
                      child: child,
                    ),
                    // Blue channel
                    if (value > 0.2 && value < 0.8)
                      Transform.translate(
                        offset: Offset(-2 * (value - 0.5).abs(), 0),
                        child: ColorFiltered(
                          colorFilter: const ColorFilter.matrix([
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0,
                            1,
                            0,
                            0,
                            0,
                            0,
                            0,
                            0.5,
                            0,
                          ]),
                          child: child,
                        ),
                      ),
                  ],
                );
              },
            )
            .then()
            .custom(
              duration: 100.ms,
              builder: (context, value, child) {
                // Add scan lines
                return Stack(
                  children: [
                    child,
                    if (value < 0.5)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: List.generate(
                                  20,
                                  (i) => i.isEven
                                      ? Colors.transparent
                                      : Colors.black.withValues(alpha: 0.05),
                                ),
                                stops: List.generate(20, (i) => i / 20),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            );

      case RetroAnimationStyle.dialUp:
        return animate(autoPlay: autoPlay, delay: effectDelay).custom(
          duration: 3.seconds,
          builder: (context, value, child) {
            // Simulate dial-up connection stages
            return Stack(
              children: [
                Opacity(opacity: value < 0.25 ? 0.3 : 1.0, child: child),
                if (value < 1.0)
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: LinearProgressIndicator(
                      value: value,
                      backgroundColor: const Color(0xFF001144),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        Color.lerp(
                          const Color(0xFF4EAEF9),
                          const Color(0xFF00FF00),
                          value,
                        )!,
                      ),
                    ),
                  ),
              ],
            );
          },
        );
    }
  }

  /// Quick fade in with pixel steps
  Widget retroFadeIn({Duration? duration, Duration? delay}) {
    return retro(
      RetroAnimationStyle.fadePixel,
      duration: duration,
      delay: delay,
    );
  }

  /// Quick slide in from left with pixel steps
  Widget retroSlideIn({Duration? duration, Duration? delay}) {
    return retro(
      RetroAnimationStyle.slidePixel,
      duration: duration,
      delay: delay,
    );
  }

  /// Quick pop in effect
  Widget retroPop({Duration? duration, Duration? delay}) {
    return retro(
      RetroAnimationStyle.pixelPop,
      duration: duration,
      delay: delay,
    );
  }

  /// Bounce in from top
  Widget retroBounce({Duration? duration, Duration? delay}) {
    return retro(
      RetroAnimationStyle.bounce8Bit,
      duration: duration,
      delay: delay,
    );
  }
}

/// Mixin for widgets that need retro press animations
mixin RetroPressAnimation {
  /// Animate the press state with shadow compression
  Widget animatePress({
    required Widget child,
    required bool isPressed,
    double shadowOffset = 4.0,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: const RetroStepCurve(steps: 4),
      transform: Matrix4.translationValues(
        0.0,
        isPressed ? shadowOffset : 0.0,
        0.0,
      ),
      child: child,
    );
  }
}

/// Animation configuration for consistent timing across the app
class RetroAnimationConfig {
  static const Duration quickDuration = Duration(milliseconds: 200);
  static const Duration normalDuration = Duration(milliseconds: 400);
  static const Duration slowDuration = Duration(milliseconds: 800);

  static const Curve defaultCurve = RetroStepCurve(steps: 8);
  static const Curve smoothCurve = RetroStepCurve(steps: 16);
  static const Curve roughCurve = RetroStepCurve(steps: 4);

  // Stagger delays for list items
  static Duration staggerDelay(int index, {int baseMs = 50}) {
    return Duration(milliseconds: index * baseMs);
  }
}

/// Painter for scanline effect
class _ScanlinePainter extends CustomPainter {
  final double position;

  _ScanlinePainter({required this.position});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.green.withValues(alpha: 0.1)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    // Draw horizontal scanline
    final y = size.height * position;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);

    // Draw subtle grid lines
    paint.color = Colors.green.withValues(alpha: 0.05);
    paint.strokeWidth = 1;

    for (double i = 0; i < size.height; i += 4) {
      canvas.drawLine(Offset(0, i), Offset(size.width, i), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScanlinePainter oldDelegate) {
    return oldDelegate.position != position;
  }
}

/// Painter for static noise effect
class _StaticNoisePainter extends CustomPainter {
  final double intensity;

  _StaticNoisePainter({required this.intensity});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    // Draw random noise pixels
    final random = DateTime.now().millisecondsSinceEpoch;
    for (int x = 0; x < size.width; x += 4) {
      for (int y = 0; y < size.height; y += 4) {
        final noise = ((x * y + random) % 100) / 100;
        if (noise < intensity * 0.3) {
          paint.color = Colors.white.withValues(alpha: noise);
          canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 4, 4),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StaticNoisePainter oldDelegate) {
    return oldDelegate.intensity != intensity;
  }
}
