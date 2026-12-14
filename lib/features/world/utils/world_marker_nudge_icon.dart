import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Geometry for compositing the `!` badge onto a style bitmap.
///
/// The canvas grows so the badge overhang never leaves the bitmap: symmetric
/// side padding keeps the avatar centred (icon-anchor is bottom-centre) and
/// top padding keeps the feet on the canvas bottom, so `icon-size` still
/// renders the *avatar* at its logical px and hit boxes stay valid.
class NudgeCompositeLayout {
  const NudgeCompositeLayout({
    required this.canvasWidth,
    required this.canvasHeight,
    required this.sourceOffset,
    required this.badgeCenter,
    required this.diameter,
    required this.strokeWidth,
    required this.fontSize,
  });

  final int canvasWidth;
  final int canvasHeight;
  final ui.Offset sourceOffset;
  final ui.Offset badgeCenter;
  final double diameter;
  final double strokeWidth;
  final double fontSize;

  double get radius => diameter / 2;
}

/// Composites the red `!` map-nudge onto a MapLibre style PNG.
///
/// Driven by session [challengeCount], never inbox notification count.
abstract final class WorldMarkerNudgeIcon {
  WorldMarkerNudgeIcon._();

  /// Badge diameter vs the avatar's shortest edge. 0.32 × 240 px ≈ 77 px,
  /// which is ~15 logical px on a 48 px Global pin — legible after scaling.
  static const double diameterFraction = 0.32;
  static const double minDiameter = 24;

  /// How far the badge pokes past the avatar's top/right edge (× radius).
  static const double overhangFraction = 0.45;

  /// Distinct style id so a nudge appearing/clearing swaps the sprite.
  static String imageId(String baseId, {required bool hasNudge}) {
    if (!hasNudge) {
      return baseId;
    }
    return 'noa-nudge-$baseId';
  }

  static NudgeCompositeLayout layoutFor({
    required int srcWidth,
    required int srcHeight,
  }) {
    final w = srcWidth.toDouble();
    final h = srcHeight.toDouble();
    final shortest = math.min(w, h);
    final diameter = math.max(shortest * diameterFraction, minDiameter);
    final radius = diameter / 2;
    final strokeWidth = (diameter * 0.08).clamp(2.0, 6.0);
    final overhang = radius * overhangFraction;
    final pad = (overhang + strokeWidth / 2).ceilToDouble();

    final canvasWidth = (w + pad * 2).ceil();
    final canvasHeight = (h + pad).ceil();
    final source = ui.Offset(pad, pad);
    final badgeCenter = ui.Offset(
      source.dx + w - radius + overhang,
      source.dy + radius - overhang,
    );
    return NudgeCompositeLayout(
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      sourceOffset: source,
      badgeCenter: badgeCenter,
      diameter: diameter,
      strokeWidth: strokeWidth,
      fontSize: (diameter * 0.62).clamp(12.0, 48.0),
    );
  }

  static Future<Uint8List> composite(Uint8List png) async {
    if (png.isEmpty) {
      return png;
    }

    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final src = frame.image;
    codec.dispose();

    final layout = layoutFor(srcWidth: src.width, srcHeight: src.height);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawImage(src, layout.sourceOffset, ui.Paint());

    final fill = ui.Paint()..color = AppColors.accent;
    canvas.drawCircle(layout.badgeCenter, layout.radius, fill);
    final stroke = ui.Paint()
      ..color = AppColors.textOnPrimary
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = layout.strokeWidth;
    canvas.drawCircle(layout.badgeCenter, layout.radius, stroke);

    final painter = TextPainter(
      text: TextSpan(
        text: '!',
        style: TextStyle(
          color: AppColors.textOnPrimary,
          fontSize: layout.fontSize,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout();
    painter.paint(
      canvas,
      ui.Offset(
        layout.badgeCenter.dx - painter.width / 2,
        layout.badgeCenter.dy - painter.height / 2,
      ),
    );
    painter.dispose();

    final picture = recorder.endRecording();
    final image = await picture.toImage(
      layout.canvasWidth,
      layout.canvasHeight,
    );
    src.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) {
      return png;
    }
    return data.buffer.asUint8List();
  }
}
