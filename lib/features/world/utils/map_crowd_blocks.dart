import 'dart:math' as math;

import 'package:noa/features/world/constants/map_cluster_constants.dart';

/// Country at a point (0: sea or unknown), as `MapCountryGrid.countryAt`.
typedef CountryAt = int Function(double lat, double lng);

/// True where the map draws water at a point (zoomed in, where the country
/// grid's ~5 km squares are too coarse for a coast).
typedef WaterAt = bool Function(double lat, double lng);

/// Web Mercator world px at one layout zoom.
class MapCrowdProjection {
  MapCrowdProjection(double layoutZoom)
    : world = 512.0 * math.pow(2.0, layoutZoom.clamp(0.0, 22.0));

  final double world;

  /// Unwrapped: −180° is 0, +180° is [world].
  double x(double lng) => (lng + 180) / 360 * world;

  double y(double lat) {
    final rad = lat.clamp(-85.05, 85.05) * math.pi / 180;
    final merc = math.log(math.tan(math.pi / 4 + rad / 2));
    return (1 - merc / math.pi) / 2 * world;
  }

  (double, double) latLng(double x, double y) {
    final wrapped = ((x % world) + world) % world;
    final lng = wrapped / world * 360 - 180;
    final t = math.pi * (1 - 2 * y / world);
    final sinh = (math.exp(t) - math.exp(-t)) / 2;
    return (math.atan(sinh) * 180 / math.pi, lng);
  }
}

/// A block: one country's land inside one square of [degrees], the unit the
/// Global crowd sizes and places avatars in ([MapCrowdBlocks.degreesFor]).
class MapCrowdBlockRef {
  const MapCrowdBlockRef(
    this.country,
    this.latIndex,
    this.lngIndex,
    this.degrees,
  );

  /// 0 for water, or when countries are unknown (the grid is not loaded
  /// yet).
  final int country;
  final int latIndex;
  final int lngIndex;
  final double degrees;

  String get id => '$country:$latIndex:$lngIndex:$degrees';

  double get south => latIndex * degrees;
  double get north => south + degrees;
  double get west => lngIndex * degrees;
  double get east => west + degrees;
}

/// How many avatars of [size] fit on a block's land inside its square: a
/// grid count, used to pick the size. The faces themselves may stand
/// anywhere on their country ([fits]), in a looser, natural pattern.
class MapCrowdRoom {
  MapCrowdRoom(
    this.block,
    this.size,
    this.projection,
    this.countryAt, {
    this.waterAt,
  }) : pitch = size + MapClusterConstants.crowdGapPx {
    left = projection.x(block.west);
    right = projection.x(block.east);
    top = projection.y(block.north);
    bottom = projection.y(block.south);
    cols = math.max(0, ((right - left) / pitch).floor());
    rows = math.max(0, ((bottom - top) / pitch).floor());
  }

  final MapCrowdBlockRef block;
  final double size;
  final double pitch;
  final MapCrowdProjection projection;
  final CountryAt? countryAt;

  /// Drawn water, checked on top of [countryAt] for a land block's faces.
  final WaterAt? waterAt;

  late final double left;
  late final double right;
  late final double top;
  late final double bottom;
  late final int cols;
  late final int rows;

  /// An avatar with feet at ([x], [y]) is on the map and (with [land])
  /// stands on the block's country, anywhere in it: the square only sizes
  /// the block. Only the feet are checked: a head may stick out over a
  /// narrow country's coast (Malaysia at the world view).
  bool fits(double x, double y, {bool land = true}) {
    if (y - size < 0 || y > projection.world) {
      return false;
    }
    final at = countryAt;
    if (!land || at == null) {
      return true;
    }
    // A water block's people stay in the water (country 0) too.
    final (lat, lng) = projection.latLng(x, y);
    if (at(lat, lng) != block.country) {
      return false;
    }
    final water = waterAt;
    return block.country == 0 || water == null || !water(lat, lng);
  }

  /// Grid slots on land, counting no further than [enough]. Big grids
  /// (zoomed in) are estimated from the block's share of land.
  int capacity(int enough) {
    final total = cols * rows;
    if (total == 0) {
      return 0;
    }
    if (total > _exactCountMaxSlots) {
      return (total * MapCrowdBlocks.landShare(block, countryAt)).floor();
    }
    final x0 = left + (right - left - cols * pitch) / 2;
    final y0 = top + (bottom - top - rows * pitch) / 2;
    var n = 0;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final x = x0 + (col + 0.5) * pitch;
        final y = y0 + row * pitch + MapClusterConstants.crowdGapPx / 2 + size;
        if (_inSquare(x, y) && fits(x, y)) {
          n++;
          if (n >= enough) {
            return n;
          }
        }
      }
    }
    return n;
  }

  bool _inSquare(double x, double y) {
    const half = MapClusterConstants.crowdGapPx / 2;
    return x - size / 2 - half >= left &&
        x + size / 2 + half <= right &&
        y - size - half >= top &&
        y + half <= bottom;
  }

  static const int _exactCountMaxSlots = 3000;
}

abstract final class MapCrowdBlocks {
  MapCrowdBlocks._();

  /// Block square (degrees): ~114 px across at the world view (zoom 3),
  /// twice a backend cell, and growing with every zoom step in, so zooming
  /// in only ever adds room (nobody shown is hidden) and a city's crowd all
  /// fits at city level.
  static const double worldDegrees = 10;

  /// Block square for a layout zoom (the same at every zoom, see
  /// [worldDegrees]).
  static double degreesFor(double layoutZoom) => worldDegrees;

  /// The block of a point: its country's land in the point's square. A
  /// point in the water (country 0) has a water block of its own (people
  /// at sea are first moved to the nearest land, see [nearestLand]).
  static MapCrowdBlockRef blockOf(
    double lat,
    double lng,
    CountryAt? countryAt,
    double degrees,
  ) => MapCrowdBlockRef(
    countryAt?.call(lat, lng) ?? 0,
    (lat / degrees).floor(),
    (lng / degrees).floor(),
    degrees,
  );

  /// The nearest land to a point at sea, within [maxDegrees], searched in
  /// rings of [stepDegrees]; null when there is none (out at sea) or no
  /// grid.
  static (double, double)? nearestLand(
    double lat,
    double lng,
    CountryAt? countryAt, {
    double maxDegrees = 3,
    double stepDegrees = 0.05,
  }) {
    if (countryAt == null) {
      return null;
    }
    final rings = (maxDegrees / stepDegrees).ceil();
    for (var k = 1; k <= rings; k++) {
      (double, double)? best;
      var bestD = double.infinity;
      for (var i = -k; i <= k; i++) {
        for (var j = -k; j <= k; j++) {
          // The ring only: its inside was searched already.
          if (i.abs() != k && j.abs() != k) {
            continue;
          }
          final pLat = lat + i * stepDegrees;
          final pLng = lng + j * stepDegrees;
          if (pLat.abs() > 85 || countryAt(pLat, pLng) == 0) {
            continue;
          }
          final dLng = j * math.cos(lat * math.pi / 180);
          final d = i * i + dLng * dLng;
          if (d < bestD) {
            bestD = d;
            best = (pLat, pLng);
          }
        }
      }
      if (best != null) {
        return best;
      }
    }
    return null;
  }

  /// Share of the block's square that is its country's land (0–1).
  static double landShare(MapCrowdBlockRef block, CountryAt? countryAt) {
    if (countryAt == null || block.country == 0) {
      return 1;
    }
    const n = 20;
    final step = block.degrees / n;
    var land = 0;
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        final lat = block.south + (i + 0.5) * step;
        final lng = block.west + (j + 0.5) * step;
        if (countryAt(lat, lng) == block.country) {
          land++;
        }
      }
    }
    return land / (n * n);
  }
}
