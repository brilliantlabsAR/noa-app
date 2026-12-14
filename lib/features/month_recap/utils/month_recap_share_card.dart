import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/month_recap/models/month_recap.dart';

/// Draws the "Your month in Noa" share card (1080 × 1350 PNG): the title,
/// the avatar's name and the month's counts on the app's island look. The
/// server sends no image; the card shows counts only, never other names.
abstract final class MonthRecapShareCard {
  static const double _w = 1080;
  static const double _h = 1350;
  static const double _pad = 96;

  static Future<Uint8List?> render(MonthRecap recap) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);

    // Sky blue page, white island with the overlay's black outline.
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, _w, _h),
      Paint()..color = AppColors.primary,
    );
    final island = RRect.fromRectAndRadius(
      const Rect.fromLTWH(_pad / 2, _pad, _w - _pad, _h - _pad * 2),
      const Radius.circular(48),
    );
    canvas.drawRRect(island, Paint()..color = Colors.white);
    canvas.drawRRect(
      island,
      Paint()
        ..color = AppColors.overlayBubbleBorder
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    // The pixel font is wide and a count can wrap: shrink everything until
    // the block fits above the "Noa" line, so nothing runs off the island.
    const footerTop = _h - _pad * 2 - 40;
    final lines = recap.stats.lines;
    final stats = lines.isEmpty ? const ['A quiet month'] : lines;
    var scale = 1.0;
    while (scale > 0.4 && _block(null, recap, stats, scale) > footerTop - 32) {
      scale -= 0.1;
    }
    _block(canvas, recap, stats, scale);
    _text(canvas, 'Noa', footerTop, size: 40, muted: true);

    final image = await recorder.endRecording().toImage(_w.toInt(), _h.toInt());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data?.buffer.asUint8List();
  }

  /// Title, name and counts from the top of the island at [scale]; draws
  /// only when [canvas] is given. Returns the bottom.
  static double _block(
    Canvas? canvas,
    MonthRecap recap,
    List<String> stats,
    double scale,
  ) {
    var y = _pad * 2;
    y = _text(canvas, recap.title, y, size: 64 * scale, bold: true);
    final who = recap.avatarName;
    if (who != null) {
      y = _text(canvas, who, y + 24 * scale, size: 40 * scale, muted: true);
    }
    y += 72 * scale;
    for (final line in stats) {
      y = _text(canvas, line, y, size: 48 * scale) + 32 * scale;
    }
    return y;
  }

  /// Draws [text] wrapped inside the island from [top] (measures only
  /// without a canvas); returns its bottom.
  static double _text(
    Canvas? canvas,
    String text,
    double top, {
    required double size,
    bool bold = false,
    bool muted = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppFonts.smooth,
          fontSize: size,
          height: 1.3,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          color: muted ? Colors.black54 : Colors.black,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: _w - _pad * 3);
    if (canvas != null) {
      painter.paint(canvas, Offset(_pad * 1.5, top));
    }
    final height = painter.height;
    painter.dispose();
    return top + height;
  }
}
