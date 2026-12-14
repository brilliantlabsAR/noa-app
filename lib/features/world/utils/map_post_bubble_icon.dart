import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';

/// Map speech bubbles for posts, drawn as style images (the map draws them
/// natively, so panning stays smooth). The look is the overlay's
/// [PixelBubble]: white (blue when mine), round corners, a dark pixel edge
/// on the bottom and right, and a stepped tail pointing at the head below.
///
/// Full bubble: the author's face inside a ring that empties as the post's
/// 24 h run out, the name, two lines of text, and a reply count (or "+N"
/// when the spot holds more posts). Mini bubble: three dots, for when full
/// bubbles would collide.
abstract final class MapPostBubbleIcon {
  MapPostBubbleIcon._();

  /// Bitmaps are drawn at 2× and shown at `icon-size` 1/2: sharp enough for
  /// pixel type, at under half the memory of 3×.
  static const double scale = 2;
  static double get iconSize => 1 / scale;

  /// Logical sizes.
  static const double fullWidth = 164;
  static const double fullBodyHeight = 50;
  static const double miniWidth = 30;
  static const double miniBodyHeight = 22;
  static const double tailHeight = 7;
  static const double _edge = 2.5;
  static const double _radius = 12;
  static const double _face = 30;

  static Color _fill(bool mine) =>
      mine ? AppColors.primary : AppColors.surfaceCardLight;
  static Color _ink(bool mine) =>
      mine ? AppColors.textOnPrimary : const Color(0xFF1A1A1A);
  static const Color _edgeColor = AppColors.overlayBubbleBorder;

  /// The full bubble. [face] is the author's decoded avatar (null: a soft
  /// placeholder). [life] 1 → full ring, 0 → empty.
  static Future<Uint8List> renderFull({
    required String name,
    required String text,
    required double life,
    required bool mine,
    int replyCount = 0,
    int morePosts = 0,
    ui.Image? face,
  }) async {
    const w = fullWidth * scale;
    const bodyH = fullBodyHeight * scale;
    const h = bodyH + tailHeight * scale + _edge * scale;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale);

    _drawBody(canvas, fullWidth, fullBodyHeight, mine);

    // Face with the life ring.
    const pad = 8.0;
    const faceCenter = Offset(pad + _face / 2, fullBodyHeight / 2);
    final ringRect = Rect.fromCircle(center: faceCenter, radius: _face / 2 + 1);
    canvas.drawCircle(
      faceCenter,
      _face / 2,
      Paint()
        ..color = (mine ? AppColors.textOnPrimary : AppColors.primary)
            .withValues(alpha: 0.18),
    );
    if (face != null) {
      canvas.save();
      canvas.clipPath(
        Path()..addOval(Rect.fromCircle(center: faceCenter, radius: _face / 2)),
      );
      // The sprite's head sits in its top half: show that part.
      final src = Rect.fromLTWH(
        face.width * 0.18,
        0,
        face.width * 0.64,
        face.width * 0.64,
      );
      canvas.drawImageRect(
        face,
        src,
        Rect.fromCircle(center: faceCenter, radius: _face / 2),
        Paint()..filterQuality = FilterQuality.none,
      );
      canvas.restore();
    }
    final ringColor = life > 0.2 ? AppColors.success : AppColors.accent;
    canvas.drawCircle(
      faceCenter,
      _face / 2 + 1,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = _ink(mine).withValues(alpha: 0.12),
    );
    canvas.drawArc(
      ringRect,
      -math.pi / 2,
      2 * math.pi * life.clamp(0.02, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round
        ..color = ringColor,
    );

    // Name + text.
    const textLeft = pad + _face + 7;
    const textWidth = fullWidth - textLeft - pad;
    final nameP = _paragraph(
      name,
      fontFamily: AppFonts.pixelBold,
      size: 7.5,
      color: _ink(mine).withValues(alpha: 0.7),
      width: textWidth - 26,
      maxLines: 1,
    );
    canvas.drawParagraph(nameP, const Offset(textLeft, 6));
    final bodyP = _paragraph(
      text.replaceAll('\n', ' '),
      fontFamily: AppFonts.pixel,
      size: 8.5,
      color: _ink(mine),
      width: textWidth,
      maxLines: 2,
      height: 1.15,
    );
    canvas.drawParagraph(bodyP, Offset(textLeft, 6 + nameP.height + 2));

    // Count chip, top right: +N posts here, else replies (a drawn speech
    // icon: an emoji needs a font the map's painter may not have).
    final replies = morePosts <= 0 && replyCount > 0;
    final chip = morePosts > 0 ? '+$morePosts' : (replies ? '$replyCount' : '');
    if (chip.isNotEmpty) {
      final chipP = _paragraph(
        chip,
        fontFamily: AppFonts.pixel,
        size: 7,
        color: mine ? AppColors.primary : AppColors.textOnPrimary,
        width: 40,
        maxLines: 1,
      );
      final icon = replies ? 9.0 : 0.0;
      final cw = chipP.longestLine + 8 + icon;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(fullWidth - cw - 6, 5, cw, chipP.height + 3),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = mine ? AppColors.textOnPrimary : AppColors.primary,
      );
      if (replies) {
        _drawChatGlyph(
          canvas,
          Offset(rect.left + 7.5, rect.top + rect.height / 2),
          6.5,
          mine ? AppColors.primary : AppColors.textOnPrimary,
        );
      }
      canvas.drawParagraph(chipP, Offset(rect.left + 4 + icon, rect.top + 1.5));
      chipP.dispose();
    }
    nameP.dispose();
    bodyP.dispose();

    return _encode(recorder, w, h);
  }

  /// The small bubble, shown where a full one would collide.
  static Future<Uint8List> renderMini({required bool mine}) async {
    const w = miniWidth * scale;
    const h = (miniBodyHeight + tailHeight + _edge) * scale;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.scale(scale);
    _drawBody(canvas, miniWidth, miniBodyHeight, mine, radius: 9);
    // Three dots: "someone is saying something here".
    final ink = Paint()..color = _ink(mine).withValues(alpha: 0.75);
    const cy = (miniBodyHeight - _edge) / 2;
    const cx = (miniWidth - _edge) / 2;
    for (final dx in const [-6.0, 0.0, 6.0]) {
      canvas.drawCircle(Offset(cx + dx, cy), 2, ink);
    }
    return _encode(recorder, w, h);
  }

  /// A tiny speech balloon centred on [c], [size] wide.
  static void _drawChatGlyph(
    ui.Canvas canvas,
    Offset c,
    double size,
    Color color,
  ) {
    final paint = Paint()..color = color;
    final h = size * 0.72;
    final body = RRect.fromRectAndRadius(
      Rect.fromCenter(center: c.translate(0, -0.6), width: size, height: h),
      Radius.circular(h * 0.4),
    );
    canvas.drawRRect(body, paint);
    final tail = Path()
      ..moveTo(c.dx - size * 0.25, body.bottom - 0.5)
      ..lineTo(c.dx - size * 0.35, body.bottom + size * 0.28)
      ..lineTo(c.dx + size * 0.05, body.bottom - 0.5)
      ..close();
    canvas.drawPath(tail, paint);
  }

  /// Rounded body with the pixel edge (bottom + right) and a stepped tail.
  static void _drawBody(
    ui.Canvas canvas,
    double width,
    double bodyHeight,
    bool mine, {
    double radius = _radius,
  }) {
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, width - _edge, bodyHeight - _edge),
      Radius.circular(radius),
    );
    final edge = Paint()..color = _edgeColor;
    final fill = Paint()..color = _fill(mine);
    // Edge: the same shape shifted down-right, under the fill.
    canvas.drawRRect(body.shift(const Offset(_edge, _edge)), edge);
    // Stepped tail (three pixel steps) under the middle.
    final cx = (width - _edge) / 2;
    const step = tailHeight / 3;
    final top = bodyHeight - _edge - 1;
    for (var i = 0; i < 3; i++) {
      final half = (3 - i) * 2.0;
      final r = Rect.fromLTWH(cx - half, top + i * step, half * 2, step + 0.5);
      canvas.drawRect(r.shift(const Offset(_edge * 0.6, _edge * 0.6)), edge);
      canvas.drawRect(r, fill);
    }
    canvas.drawRRect(body, fill);
  }

  static ui.Paragraph _paragraph(
    String text, {
    required String fontFamily,
    required double size,
    required Color color,
    required double width,
    required int maxLines,
    double height = 1.0,
    TextAlign align = TextAlign.left,
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: align,
              maxLines: maxLines,
              ellipsis: '…',
              fontFamily: fontFamily,
              fontSize: size,
              height: height,
            ),
          )
          ..pushStyle(ui.TextStyle(color: color))
          ..addText(text);
    final p = builder.build()..layout(ui.ParagraphConstraints(width: width));
    return p;
  }

  static Future<Uint8List> _encode(
    ui.PictureRecorder recorder,
    double w,
    double h,
  ) async {
    final picture = recorder.endRecording();
    ByteData? data;
    try {
      final image = await picture.toImage(w.round(), h.round());
      try {
        data = await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
    if (data == null) {
      throw StateError('post bubble png encode failed');
    }
    return data.buffer.asUint8List();
  }
}
