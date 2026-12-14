import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:noa/widgets/theme/shared_widget_theme.dart';

/// Variant styles for BaseContainer
enum BaseContainerVariant {
  standard, // 12px rounded corners
  compact, // 8px rounded corners
  pill, // Fully rounded pill shape
}

/// Shadow/elevation presets for BaseContainer
enum BaseContainerElevation { none, subtle, medium, strong }

/// Universal base container widget for consistent UI design across the app.
///
/// Replaces old SteppedClipper-based retro containers with modern, smooth design.
/// Based on BluetoothInlinePanel aesthetic with configurable variants.
class BaseContainer extends StatefulWidget {
  /// Child widget to display inside the container
  final Widget child;

  /// Container variant (affects border radius)
  final BaseContainerVariant variant;

  /// Elevation/shadow strength
  final BaseContainerElevation elevation;

  /// Solid background color (overridden by gradient if provided)
  final Color? backgroundColor;

  /// Optional gradient background (takes precedence over backgroundColor)
  final Gradient? gradient;

  /// Optional border color
  final Color? borderColor;

  /// Border width (default: 1.0)
  final double borderWidth;

  /// Optional glow effect color (creates glowing border)
  final Color? glowColor;

  /// Glow blur radius when glowColor is provided
  final double glowBlurRadius;

  /// Padding inside the container
  final EdgeInsetsGeometry? padding;

  /// Margin outside the container
  final EdgeInsetsGeometry? margin;

  /// Width of the container
  final double? width;

  /// Height of the container
  final double? height;

  /// OnTap callback - enables tap animation when provided
  final VoidCallback? onTap;

  /// Scale factor when tapped (default: 0.98)
  final double tapScale;

  const BaseContainer({
    super.key,
    required this.child,
    this.variant = BaseContainerVariant.standard,
    this.elevation = BaseContainerElevation.subtle,
    this.backgroundColor,
    this.gradient,
    this.borderColor,
    this.borderWidth = 1.0,
    this.glowColor,
    this.glowBlurRadius = 8.0,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.onTap,
    this.tapScale = 0.98,
  });

  @override
  State<BaseContainer> createState() => _BaseContainerState();
}

class _BaseContainerState extends State<BaseContainer>
    with SingleTickerProviderStateMixin {
  late AnimationController _scaleController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _scaleController = AnimationController(
      duration: const Duration(milliseconds: 100),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: widget.tapScale).animate(
      CurvedAnimation(parent: _scaleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _scaleController.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails details) {
    if (widget.onTap != null) {
      _scaleController.forward();
    }
  }

  void _handleTapUp(TapUpDetails details) {
    if (widget.onTap != null) {
      _scaleController.reverse();
    }
  }

  void _handleTapCancel() {
    if (widget.onTap != null) {
      _scaleController.reverse();
    }
  }

  /// Get border radius based on variant
  BorderRadius _getBorderRadius() {
    switch (widget.variant) {
      case BaseContainerVariant.standard:
        return BorderRadius.circular(12);
      case BaseContainerVariant.compact:
        return BorderRadius.circular(8);
      case BaseContainerVariant.pill:
        return BorderRadius.circular(1000); // Fully rounded
    }
  }

  /// Get box shadow based on elevation
  List<BoxShadow> _getBoxShadow(BuildContext context) {
    if (widget.elevation == BaseContainerElevation.none) {
      return [];
    }

    final shadowColor = Colors.black.withValues(alpha: 0.08);

    switch (widget.elevation) {
      case BaseContainerElevation.none:
        return [];
      case BaseContainerElevation.subtle:
        return [
          BoxShadow(
            color: shadowColor,
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ];
      case BaseContainerElevation.medium:
        return [
          BoxShadow(
            color: shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ];
      case BaseContainerElevation.strong:
        return [
          BoxShadow(
            color: shadowColor,
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ];
    }
  }

  /// Get glow box shadow if glowColor is provided
  List<BoxShadow> _getGlowShadow() {
    if (widget.glowColor == null) return [];

    return [
      BoxShadow(
        color: widget.glowColor!.withValues(alpha: 0.4),
        blurRadius: widget.glowBlurRadius,
        offset: const Offset(0, 0),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final borderRadius = _getBorderRadius();
    final boxShadow = [..._getBoxShadow(context), ..._getGlowShadow()];

    // Determine background color
    final effectiveBackgroundColor =
        widget.backgroundColor ?? Theme.of(context).colorScheme.surface;

    // Determine border color
    final effectiveBorderColor =
        widget.borderColor ??
        Theme.of(context).colorScheme.outline.withValues(alpha: 0.5);

    final containerDecoration = BoxDecoration(
      color: widget.gradient == null ? effectiveBackgroundColor : null,
      gradient: widget.gradient,
      borderRadius: borderRadius,
      border: Border.all(
        color: effectiveBorderColor,
        width: widget.borderWidth,
      ),
      boxShadow: boxShadow,
    );

    Widget container = Container(
      width: widget.width,
      height: widget.height,
      margin: widget.margin,
      decoration: containerDecoration,
      clipBehavior: Clip.antiAlias,
      child: widget.padding != null
          ? Padding(padding: widget.padding!, child: widget.child)
          : widget.child,
    );

    // Wrap with tap gesture and scale animation if onTap is provided
    if (widget.onTap != null) {
      container = GestureDetector(
        onTapDown: _handleTapDown,
        onTapUp: _handleTapUp,
        onTapCancel: _handleTapCancel,
        onTap: widget.onTap,
        child: ScaleTransition(scale: _scaleAnimation, child: container),
      );
    }

    return container;
  }
}

/// Specialized container with section header (title + optional icon)
///
/// Replaces AccountCoverWidget from settings_page.dart
class BaseContainerWithHeader extends StatelessWidget {
  final String title;
  final String? iconAssetPath;
  final Color? iconColor;
  final List<Widget> children;
  final BaseContainerVariant variant;
  final BaseContainerElevation elevation;
  final Color? backgroundColor;
  final Gradient? gradient;
  final Color? borderColor;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;

  const BaseContainerWithHeader({
    super.key,
    required this.title,
    this.iconAssetPath,
    this.iconColor,
    required this.children,
    this.variant = BaseContainerVariant.standard,
    this.elevation = BaseContainerElevation.subtle,
    this.backgroundColor,
    this.gradient,
    this.borderColor,
    this.padding,
    this.margin,
  });

  @override
  Widget build(BuildContext context) {
    final accentColor = iconColor ?? const Color(0xFF292929);

    return BaseContainer(
      variant: variant,
      elevation: elevation,
      backgroundColor: backgroundColor,
      gradient: gradient,
      borderColor: borderColor,
      padding:
          padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: margin,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (iconAssetPath != null) ...[
                SvgPicture.asset(
                  iconAssetPath!,
                  width: 16,
                  height: 16,
                  colorFilter: ColorFilter.mode(accentColor, BlendMode.srcIn),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: SharedWidgetTheme.collapsibleTitle(context)
                      .copyWith(color: accentColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}
