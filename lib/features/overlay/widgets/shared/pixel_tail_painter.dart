import 'package:material_ui/material_ui.dart';

/// Draws the pixel-stair tail beneath a [PixelBubble].
///
/// The staircase shape mirrors the original Genesis [TransparentBubble] tail
/// so visual consistency is preserved across all three flows.
///
/// Pass explicit [fillColor] and [borderColor] so the painter can match
/// any bubble background without coupling to a specific colour constant.
class PixelTailPainter extends CustomPainter {
  final Color fillColor;
  final Color borderColor;

  const PixelTailPainter({required this.fillColor, required this.borderColor});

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

    // Stair steps descend left-to-right, forming the bottom bubble pointer.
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

    // Subtle drop shadow
    // final shadow = Paint()
    //   ..color = Colors.black.withValues(alpha: 0.85)
    //   ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);
    // canvas.drawPath(path.shift(const Offset(2, 2)), shadow);

    canvas.drawPath(path, fill);
    canvas.drawPath(path, border);
  }

  @override
  bool shouldRepaint(PixelTailPainter oldDelegate) =>
      fillColor != oldDelegate.fillColor ||
      borderColor != oldDelegate.borderColor;
}
