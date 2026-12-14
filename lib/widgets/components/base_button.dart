import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/widgets/svg_icon.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Variants for BaseButton styling
enum ButtonVariant {
  /// Primary action button with filled background
  primary,

  /// Secondary action button with subtle styling
  secondary,

  /// Text-only button with minimal styling
  text,
}

/// Flat, pixel-inspired retro button (no 3D, no gradients)
///
/// Goals vs old version:
/// - Remove twin-shadow/stepped 3D look
/// - Use crisp 2px border, subtle tinted fill
/// - Keep DogicaPixel typography, hover scanlines, and haptics
/// - Preserve public API for drop-in replacement
///
/// Icon Usage:
/// - Preferred: Pass raw icon string (e.g., AppIcons.add)
/// - Legacy: Pre-built Widget icons are also supported
class BaseButton extends StatefulWidget {
  final String text;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final Color? primaryColor; // if null, uses standardized primary blue
  final Color? textColor; // if null, derived from onPrimary
  final double width;
  final double height;
  final bool enabled;
  final dynamic icon; // Can be String (icon data), IconData, or Widget
  final double iconSize;
  final bool haptics;
  final bool loading;
  final int steps;
  final double stepSize;
  final bool animatedGlow;
  final Color? glowColor;
  final double glowWidth;
  final double? fillOpacity; // override default face opacity
  final ButtonVariant variant;

  const BaseButton({
    super.key,
    required this.text,
    this.onPressed,
    this.onLongPress,
    this.primaryColor,
    this.textColor,
    this.width = 120,
    this.height = 40,
    this.enabled = true,
    this.icon,
    this.iconSize = 18,
    this.haptics = true,
    this.loading = false,
    this.steps = 3,
    this.stepSize = 3.0,
    this.animatedGlow = false,
    this.glowColor,
    this.glowWidth = 2.0,
    this.fillOpacity,
    this.variant = ButtonVariant.primary,
  });

  @override
  State<BaseButton> createState() => _BaseButtonState();
}

class _BaseButtonState extends State<BaseButton>
    with TickerProviderStateMixin, RetroPressAnimation {
  bool _hovered = false;
  bool _pressed = false;
  late final AnimationController _dotsCtrl;
  AnimationController? _glowCtrl;

  /// Standardized primary blue color (uses centralized AppColors)
  static const Color _defaultPrimaryColor = AppColors.primaryColor;

  /// Standardized button text color (uses centralized AppColors)
  static const Color _defaultTextColor = AppColors.textColorWhite;

  @override
  void initState() {
    super.initState();
    _dotsCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.loading) {
      _dotsCtrl.repeat();
    }
    // _glowCtrl is created lazily in build when animatedGlow is enabled.
  }

  @override
  void didUpdateWidget(covariant BaseButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The loading dots tick only while they are shown.
    if (widget.loading && !_dotsCtrl.isAnimating) {
      _dotsCtrl.repeat();
    } else if (!widget.loading && _dotsCtrl.isAnimating) {
      _dotsCtrl.stop();
    }
  }

  @override
  void dispose() {
    _dotsCtrl.dispose();
    _glowCtrl?.dispose();
    super.dispose();
  }

  Widget _buildContent(Color textColor, bool isDisabled) {
    if (widget.icon != null) {
      // If text is empty or only whitespace, show icon only
      if (widget.text.trim().isEmpty) {
        return _renderIcon(textColor, isDisabled);
      }

      // If both icon and text exist, use Row layout
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _renderIcon(textColor, isDisabled),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              widget.text,
              textAlign: TextAlign.center,
              style: SharedWidgetTheme.buttonLabel(context).copyWith(
                color: textColor.withValues(alpha: isDisabled ? 0.55 : 1.0),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    }
    return Text(
      widget.text,
      textAlign: TextAlign.center,
      style: SharedWidgetTheme.buttonLabel(
        context,
      ).copyWith(color: textColor.withValues(alpha: isDisabled ? 0.55 : 1.0)),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _renderIcon(Color textColor, bool isDisabled) {
    if (widget.icon == null) return const SizedBox.shrink();

    // Handle String icon data (preferred approach)
    if (widget.icon is String) {
      return SvgIcon(
        widget.icon as String,
        size: widget.iconSize,
        color: textColor.withValues(alpha: isDisabled ? 0.6 : 1.0),
      );
    }

    // Handle Widget icons (backwards compatibility)
    if (widget.icon is Widget) {
      final iconWidget = widget.icon as Widget;

      if (iconWidget is SvgIcon) {
        return SvgIcon(
          iconWidget.icon,
          size: widget.iconSize,
          color: textColor.withValues(alpha: isDisabled ? 0.6 : 1.0),
        );
      }

      // Fallback for other widgets
      return SizedBox(
        width: widget.iconSize,
        height: widget.iconSize,
        child: Opacity(opacity: isDisabled ? 0.6 : 1.0, child: iconWidget),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = widget.primaryColor ?? _defaultPrimaryColor;
    final surface = theme.colorScheme.surface;
    final isDisabled =
        !widget.enabled || widget.onPressed == null || widget.loading;

    // Ensure glow controller exists only when needed; fixes hot-reload edge cases.
    if (widget.animatedGlow && _glowCtrl == null) {
      _glowCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 4000),
      )..repeat();
    } else if (!widget.animatedGlow && _glowCtrl != null) {
      _glowCtrl!.dispose();
      _glowCtrl = null;
    }

    // Flat fill + crisp border derived from primary color
    const defaultAlpha = 1.0;
    final fill = base.withValues(
      alpha: (widget.fillOpacity ?? defaultAlpha).clamp(0.0, 1.0),
    );
    // Estimate the face color as it will appear by compositing the semi-transparent
    // fill over the current surface. Use that to pick a contrasting label color.
    final faceSample = _compositeOver(fill, surface);
    final faceLum = faceSample.computeLuminance();
    // Bias towards white text for clarity unless the face is very bright.
    final onBase =
        widget.textColor ??
        (faceLum < 0.75
            ? _defaultTextColor
            : SharedWidgetTheme.buttonLabelOnLight);
    final borderColor = isDisabled ? Colors.grey.withValues(alpha: 0.6) : base;
    final hoverBorder = HSLColor.fromColor(base)
        .withLightness(
          (HSLColor.fromColor(base).lightness + 0.1).clamp(0.0, 1.0),
        )
        .toColor();

    final label = widget.loading
        ? _ResponsiveDots(
            ctrl: _dotsCtrl,
            color: onBase,
            availableWidth: widget.width - 24,
          ) // Account for padding
        : _buildContent(onBase, isDisabled);

    // Hover-only behaviors removed for clarity; mobile-first.

    final face = AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: const RetroStepCurve(steps: 4),
      width: widget.width,
      height: widget.height,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _hovered && !isDisabled ? hoverBorder : borderColor,
          width: 2,
        ),
        boxShadow: [
          if (!isDisabled)
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: _pressed ? 2 : 6,
              offset: Offset(0, _pressed ? 1 : 4),
            ),
        ],
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: label,
    );

    final button = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      cursor: isDisabled
          ? SystemMouseCursors.forbidden
          : SystemMouseCursors.click,
      child: GestureDetector(
        onTapDown: isDisabled
            ? null
            : (_) {
                setState(() => _pressed = true);
                if (widget.haptics) HapticFeedback.lightImpact();
              },
        onTapCancel: isDisabled ? null : () => setState(() => _pressed = false),
        onTapUp: isDisabled
            ? null
            : (_) {
                setState(() => _pressed = false);
              },
        onTap: isDisabled ? null : widget.onPressed,
        onLongPress: isDisabled ? null : widget.onLongPress,
        behavior: HitTestBehavior.opaque,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Animated outer glow/fuse effect strictly on the border path (outside only)
            if (widget.animatedGlow && !isDisabled && _glowCtrl != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _glowCtrl!,
                    builder: (_, _) {
                      final glowBase = widget.glowColor ?? base;
                      final hsl = HSLColor.fromColor(glowBase);
                      final darker = hsl
                          .withLightness((hsl.lightness * 0.6).clamp(0.0, 1.0))
                          .toColor();
                      return CustomPaint(
                        painter: _GlowSweepPainter(
                          color: darker,
                          progress: _glowCtrl!.value,
                          width: widget.glowWidth,
                          radius: 8,
                        ),
                      );
                    },
                  ),
                ),
              ),
            animatePress(isPressed: _pressed, shadowOffset: 2.0, child: face),
          ],
        ),
      ),
    );

    return button;
  }
}

class _ResponsiveDots extends StatelessWidget {
  final AnimationController ctrl;
  final Color color;
  final double availableWidth;

  const _ResponsiveDots({
    required this.ctrl,
    required this.color,
    required this.availableWidth,
  });

  @override
  Widget build(BuildContext context) {
    // Calculate optimal configuration based on available width
    final config = _calculateDotConfiguration(availableWidth);

    if (config.useSingleDot) {
      // For very narrow spaces, use a single pulsing dot
      return AnimatedBuilder(
        animation: ctrl,
        builder: (_, _) {
          final opacity = 0.35 + (0.65 * ((ctrl.value * 2) % 1.0));
          return Opacity(
            opacity: opacity.clamp(0.35, 1.0),
            child: Container(
              width: config.dotSize,
              height: config.dotSize,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          );
        },
      );
    }

    // Use multiple dots with calculated spacing
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(config.dotCount, (i) {
        return AnimatedBuilder(
          animation: ctrl,
          builder: (_, _) {
            final t = (ctrl.value + i / config.dotCount) % 1.0;
            final opacity = (t < 0.5) ? 0.35 + t : 0.35 + (1 - t);
            return Container(
              width: config.dotSize,
              height: config.dotSize,
              margin: EdgeInsets.symmetric(horizontal: config.spacing / 2),
              child: Opacity(
                opacity: opacity.clamp(0.35, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
              ),
            );
          },
        );
      }),
    );
  }
}

class _DotConfiguration {
  final int dotCount;
  final double dotSize;
  final double spacing;
  final bool useSingleDot;

  const _DotConfiguration({
    required this.dotCount,
    required this.dotSize,
    required this.spacing,
    required this.useSingleDot,
  });
}

_DotConfiguration _calculateDotConfiguration(double availableWidth) {
  // For very narrow spaces (< 20px), use single pulsing dot
  if (availableWidth < 20) {
    return const _DotConfiguration(
      dotCount: 1,
      dotSize: 6,
      spacing: 0,
      useSingleDot: true,
    );
  }

  // For narrow spaces (20-35px), use 2 smaller dots
  if (availableWidth < 35) {
    return const _DotConfiguration(
      dotCount: 2,
      dotSize: 6,
      spacing: 2,
      useSingleDot: false,
    );
  }

  // For medium spaces (35-50px), use 3 smaller dots
  if (availableWidth < 50) {
    return const _DotConfiguration(
      dotCount: 3,
      dotSize: 6,
      spacing: 2,
      useSingleDot: false,
    );
  }

  // For larger spaces, use the original 3 dots with full size
  return const _DotConfiguration(
    dotCount: 3,
    dotSize: 10,
    spacing: 3,
    useSingleDot: false,
  );
}

// Composite a semi-transparent foreground color over an opaque background color.
// Assumes `bg` is opaque. Returns an opaque color suitable for luminance checks.
Color _compositeOver(Color fg, Color bg) {
  // Use new channel accessors (r,g,b,a in 0..1) to avoid deprecation warnings.
  final a = fg.a.clamp(0.0, 1.0);
  final invA = 1.0 - a;
  int mix(double f, double b) =>
      ((f * a + b * invA) * 255.0).round().clamp(0, 255);
  return Color.fromARGB(255, mix(fg.r, bg.r), mix(fg.g, bg.g), mix(fg.b, bg.b));
}

class _GlowSweepPainter extends CustomPainter {
  final Color color;
  final double progress; // 0..1 rotation
  final double width;
  final double radius;

  _GlowSweepPainter({
    required this.color,
    required this.progress,
    required this.width,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final base = RRect.fromRectAndRadius(
      rect.deflate(width / 2),
      Radius.circular(radius),
    );

    // A very thin sweep highlight exactly on top of the existing border
    final gradient = SweepGradient(
      colors: [
        Colors.transparent,
        color.withValues(alpha: 0.0),
        color.withValues(alpha: 0.9),
        color.withValues(alpha: 0.0),
        Colors.transparent,
      ],
      stops: const [0.0, 0.62, 0.66, 0.70, 1.0],
      transform: GradientRotation(progress * 6.283185307179586),
    );

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..shader = gradient.createShader(rect);

    final path = Path()..addRRect(base);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _GlowSweepPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.width != width ||
        oldDelegate.radius != radius;
  }
}
