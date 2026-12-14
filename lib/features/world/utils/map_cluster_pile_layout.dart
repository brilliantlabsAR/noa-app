import 'dart:math' as math;

import 'package:noa/features/world/utils/map_cluster_avatar_rules.dart';

/// Pixel offsets for Global cluster piles (WM_AvatarClusterRules chart): the
/// lead (highest rank, largest) stands at the back centre and smaller
/// satellites fan out across the front.
///
/// Positions are packed from the actual sprite sizes so no two faces ever
/// intersect, whatever the art: each satellite sits tangent to the lead
/// (plus [gapPx]) on a fixed bearing, and the bearings are spread so
/// neighbouring satellites clear each other too (see the layout test).
///
/// Offsets are feet-anchored (icon-anchor bottom, +y down). The front-most
/// feet sit on the geo point; everything else is above it, so the hit box is
/// simply [hitHeightFor] tall above the anchor.
abstract final class MapClusterPileLayout {
  MapClusterPileLayout._();

  static const double gapPx = 2;

  /// Satellite bearings (degrees from straight-down, negative = left) keyed by
  /// satellite count. Duo: one to the front-right (side by side). City: two
  /// flanking below. Hub: three / four across the front arc.
  static const Map<int, List<double>> _bearings = {
    1: [65],
    2: [-32, 32],
    3: [-48, 0, 48],
    4: [-68, -23, 23, 68],
  };

  /// Face sizes for [n] at [baseSize].
  static List<double> sizesFor(int n, double baseSize) {
    return [
      for (var i = 0; i < n; i++)
        baseSize * MapClusterAvatarRules.sizeScaleForIndex(i, n),
    ];
  }

  /// Feet offsets (x, y) per slot; index 0 = lead.
  static List<(double, double)> feetOffsets(List<double> sizes) {
    final n = sizes.length;
    if (n == 0) {
      return const [];
    }
    final lead = sizes[0];
    // Centres relative to the lead centre.
    final centres = <(double, double)>[(0, 0)];
    final bearings = _bearings[(n - 1).clamp(0, 4)] ?? const <double>[];
    for (var i = 1; i < n; i++) {
      final deg = i - 1 < bearings.length ? bearings[i - 1] : 0.0;
      final rad = deg * math.pi / 180;
      final d = lead / 2 + sizes[i] / 2 + gapPx;
      centres.add((d * math.sin(rad), d * math.cos(rad)));
    }
    // Feet = centre + half size; then lift so the lowest feet sit on y = 0
    // and centre the pile's horizontal extent on the anchor.
    var maxFeet = double.negativeInfinity;
    var minX = double.infinity;
    var maxX = double.negativeInfinity;
    final feet = <(double, double)>[];
    for (var i = 0; i < n; i++) {
      final x = centres[i].$1;
      final y = centres[i].$2 + sizes[i] / 2;
      feet.add((x, y));
      maxFeet = math.max(maxFeet, y);
      minX = math.min(minX, x - sizes[i] / 2);
      maxX = math.max(maxX, x + sizes[i] / 2);
    }
    final shiftX = (minX + maxX) / 2;
    return [for (final f in feet) (f.$1 - shiftX, f.$2 - maxFeet)];
  }

  /// X offsets (px); index 0 = lead.
  static List<double> offsetXs(List<double> sizes) {
    return [for (final f in feetOffsets(sizes)) f.$1];
  }

  /// Y offsets (px): lead back (−y), satellites forward (toward 0).
  static List<double> offsetYs(List<double> sizes, double baseSize) {
    return [for (final f in feetOffsets(sizes)) f.$2];
  }

  /// Lower sort-key draws behind; lead = 0, front satellites last.
  static int sortKeyForIndex(int index) => index;

  static double hitWidthFor(int count, double baseSize) {
    if (count <= 0) {
      return baseSize;
    }
    final sizes = sizesFor(count, baseSize);
    final xs = offsetXs(sizes);
    var minX = 0.0;
    var maxX = 0.0;
    for (var i = 0; i < sizes.length; i++) {
      // Drawn extent only — a wider box let taps beside the pile select it.
      minX = math.min(minX, xs[i] - sizes[i] / 2);
      maxX = math.max(maxX, xs[i] + sizes[i] / 2);
    }
    return (maxX - minX) + 8;
  }

  /// Drawn (width, height) in px of a pile of [faces] at [baseSize], with no
  /// tap padding: the box a neighbouring pile must not touch. The anchor is
  /// at the bottom centre.
  static (double, double) drawnExtent(int faces, double baseSize) {
    return (
      hitWidthFor(faces, baseSize) - 8,
      hitHeightFor(faces, baseSize) - 4,
    );
  }

  /// From the front-most feet (anchor) up to the top of the highest face.
  static double hitHeightFor(int count, double baseSize) {
    if (count <= 0) {
      return baseSize;
    }
    final sizes = sizesFor(count, baseSize);
    final feet = feetOffsets(sizes);
    var top = 0.0;
    for (var i = 0; i < sizes.length; i++) {
      top = math.min(top, feet[i].$2 - sizes[i]);
    }
    return -top + 4;
  }
}
