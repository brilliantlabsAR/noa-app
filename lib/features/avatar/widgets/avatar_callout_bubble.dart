import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Pixel-stair speech bubble in the overlay (Genesis) look.
///
/// Local mirror of the overlay bubble tokens — feature widgets from
/// `features/overlay` are not importable here.
class AvatarCalloutBubble extends StatelessWidget {
  const AvatarCalloutBubble({
    super.key,
    required this.child,
    this.isBlue = false,
    this.tailOnLeft = true,
    this.tailCentered = false,
    this.showTail = true,
    this.borderRadius = 0,
    this.borderWidth = 2,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  });

  final Widget child;
  final bool isBlue;

  /// Tail sits bottom-left (NPC) or bottom-right (player).
  final bool tailOnLeft;

  /// Symmetric tail centred under the box (the callout over the avatar);
  /// overrides [tailOnLeft].
  final bool tailCentered;

  /// False = the box alone (rows of the centre event list).
  final bool showTail;

  /// 0 = square Genesis box; the avatar callout uses the rounded home look.
  final double borderRadius;
  final double borderWidth;
  final EdgeInsets padding;

  static Color fill(BuildContext context, {required bool isBlue}) {
    return isBlue
        ? AppColors.userBubbleBg
        : AppColors.overlayBubbleSurface(context);
  }

  static Color text(BuildContext context, {required bool isBlue}) {
    return isBlue ? AppColors.userBubbleText : AppColors.textPrimary(context);
  }

  @override
  Widget build(BuildContext context) {
    final fillColor = fill(context, isBlue: isBlue);
    const borderColor = AppColors.overlayBubbleBorder;
    final box = DecoratedBox(
      decoration: BoxDecoration(
        color: fillColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: Padding(
        padding: padding,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: text(context, isBlue: isBlue)),
          child: child,
        ),
      ),
    );
    if (!showTail) {
      return box;
    }
    if (tailCentered) {
      // Home-bubble look: the tail overlaps the bottom border so the box and
      // tail read as one shape (same construction as FloatingChatBubble).
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: EdgeInsets.only(bottom: _centerTailSize.height - 1),
            child: box,
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: CustomPaint(
                size: _centerTailSize,
                painter: _CalloutCenterTailPainter(
                  fillColor: fillColor,
                  borderColor: borderColor,
                  borderWidth: borderWidth,
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: tailOnLeft
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        box,
        Padding(
          padding: EdgeInsets.only(
            left: tailOnLeft ? 16 : 0,
            right: tailOnLeft ? 0 : 16,
          ),
          child: CustomPaint(
            size: const Size(24, 16),
            painter: _CalloutTailPainter(
              fillColor: fillColor,
              borderColor: borderColor,
              flip: !tailOnLeft,
            ),
          ),
        ),
      ],
    );
  }

  /// Tail box; the top [borderWidth] rows sit over the bubble border.
  static const Size _centerTailSize = Size(24, 18);
}

class _CalloutTailPainter extends CustomPainter {
  const _CalloutTailPainter({
    required this.fillColor,
    required this.borderColor,
    required this.flip,
  });

  final Color fillColor;
  final Color borderColor;
  final bool flip;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;
    final border = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.square;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(0, 4)
      ..lineTo(6, 4)
      ..lineTo(6, 8)
      ..lineTo(12, 8)
      ..lineTo(12, 12)
      ..lineTo(18, 12)
      ..lineTo(18, 16)
      ..lineTo(24, 16)
      ..lineTo(24, 0);
    if (flip) {
      canvas.save();
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
    // Hide the seam between box and tail.
    canvas.drawLine(
      const Offset(2, 0),
      const Offset(22, 0),
      Paint()
        ..color = fillColor
        ..strokeWidth = 3,
    );
    if (flip) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_CalloutTailPainter old) {
    return fillColor != old.fillColor ||
        borderColor != old.borderColor ||
        flip != old.flip;
  }
}

/// Home-page bubble tail: straight left edge, pixel stairs on the right
/// (mirror of the chat bubble stair). No top stroke, so it merges into the
/// box it overlaps.
class _CalloutCenterTailPainter extends CustomPainter {
  const _CalloutCenterTailPainter({
    required this.fillColor,
    required this.borderColor,
    required this.borderWidth,
  });

  final Color fillColor;
  final Color borderColor;
  final double borderWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()
      ..color = fillColor
      ..style = PaintingStyle.fill;

    final border = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = borderWidth
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.miter;

    final b = borderWidth;

    // Same shape as the original, mirrored horizontally:
    // starts from the right and steps toward the left.
    final path = Path()
      ..moveTo(size.width, 0)
      ..lineTo(size.width, b + 3)
      ..lineTo(size.width - 6, b + 3)
      ..lineTo(size.width - 6, b + 7)
      ..lineTo(size.width - 12, b + 7)
      ..lineTo(size.width - 12, b + 11)
      ..lineTo(size.width - 18, b + 11)
      ..lineTo(size.width - 18, size.height)
      ..lineTo(size.width - 24, size.height)
      ..lineTo(size.width - 24, 0);

    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(_CalloutCenterTailPainter old) {
    return fillColor != old.fillColor ||
        borderColor != old.borderColor ||
        borderWidth != old.borderWidth;
  }
}
