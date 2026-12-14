import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/theme/world_theme.dart';

/// The soft "show more" dot beside a pile that holds more people than it
/// draws: a thin "⋯", no count. Tapping it opens the list of everyone in the pile.
abstract final class MapMoreBadge {
  MapMoreBadge._();

  /// Feature `kind` and `userId` prefix of a badge symbol.
  static const String kind = 'more';
  static const String userIdPrefix = 'more:';

  /// The marker's label: "show more", a thin ellipsis with no count (drawn
  /// as three small dots, see [render]).
  static const String moreLabel = '⋯';

  /// Names the soft-dot drawing: a style that still holds an older badge
  /// under the same label must not keep drawing it.
  static String imageIdFor(String label) =>
      'noa-more-soft-${label == moreLabel ? 'ellipsis' : label}';

  /// Bitmap width. Same reference width as avatar icons, so
  /// [iconSize] × [MapNativeLayerConstants.iconLayoutReferencePx] is its
  /// logical width, as every hit test assumes.
  static int get _imageWidthPx => MapNativeLayerConstants.iconLayoutReferencePx;

  static double get iconSize =>
      MapClusterConstants.moreBadgeWidthPx / _imageWidthPx;

  /// Soft dot PNG for [label] at the icon reference width. It must stay
  /// quieter than the avatars it sits beside: a see-through white dot with
  /// a faint map-blue rim, no dark outline, and the label small in a muted
  /// blue ([moreLabel] as three dots; any other text shrinks to fit).
  static Future<Uint8List> render(String label) async {
    final scale = _imageWidthPx / MapClusterConstants.moreBadgeWidthPx;
    final width = _imageWidthPx.toDouble();
    final height = MapClusterConstants.moreBadgeHeightPx * scale;
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final rim = 1 * scale;
    final center = Offset(width / 2, height / 2);
    final radius = (width < height ? width : height) / 2 - rim / 2;
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = AppColors.surfaceCardLight.withValues(alpha: 0.78),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = AppColors.primary.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = rim,
    );
    if (label == moreLabel) {
      // Three small, light dots: the pixel font has no ellipsis.
      final dot = Paint()..color = _ink;
      final r = 1.1 * scale;
      final step = 4.2 * scale;
      for (var i = -1; i <= 1; i++) {
        canvas.drawCircle(center + Offset(i * step, 0), r, dot);
      }
      return _encode(recorder, width, height);
    }
    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(
          fontFamily: AppFonts.pixel,
          fontSize: 8 * scale,
          color: _ink,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    // Longer labels shrink to stay inside the dot.
    final room = (radius - rim) * 2 * 0.74;
    final fit = text.width > room ? room / text.width : 1.0;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.scale(fit);
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    canvas.restore();
    text.dispose();
    return _encode(recorder, width, height);
  }

  static Future<Uint8List> _encode(
    ui.PictureRecorder recorder,
    double width,
    double height,
  ) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.round(), height.round());
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) {
      throw StateError('more badge png encode failed');
    }
    return data.buffer.asUint8List();
  }

  /// The count's colour: the map's own deep blue, softened.
  static final Color _ink = WorldTheme.typeaheadHighlight.withValues(
    alpha: 0.72,
  );
}
