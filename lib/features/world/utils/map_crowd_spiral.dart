part of 'map_crowd_layout.dart';

/// Everyone in [people] order on their own point or the nearest free spot
/// of a sunflower spiral round it; a "+N" marker when anyone is left out
/// (it takes the last face's spot when there is no other).
_Laid _spiralFill({
  required MapCrowdRoom room,
  required (double, double) center,
  required List<_Person> people,
  required List<_Box> pinBoxes,
  required _Occupancy occupied,
  required MapCrowdBlock? keep,
  required bool needMarker,
  bool stopAtFirstMiss = false,
}) {
  final size = room.size;
  final pitch = room.pitch;
  final world = room.projection.world;
  // This block's own faces so far: a size that leaves anyone out is
  // tried again smaller, so they join [occupied] only when the block is
  // done (the caller adds them).
  final mine = _Occupancy(world);
  bool free(double x, double y, {bool land = true}) {
    // Cheapest first: the land check projects the spot back to lat/lng.
    if (!occupied.free(x, y, size, _gap) ||
        !mine.free(x, y, size, _gap) ||
        !room.fits(x, y, land: land)) {
      return false;
    }
    for (final b in pinBoxes) {
      if (b.hits(x, y, size, _gap, world)) {
        return false;
      }
    }
    return true;
  }

  void stand(double x, double y) => mine.add(x, y, size);

  // Spiral spots round a point, nearest first, out to [_spiralReachPx].
  const reach = _spiralReachPx;
  final spread = pitch * _spiralSpread;
  final spots = math
      .min(_maxSpiralSpots, (reach / spread) * (reach / spread) + 1)
      .ceil();
  // Spots only fill up during a fill, so a spiral from the same point (many
  // people share a snapped point) goes on from where the last one stopped.
  final nextSpot = <(double, double, bool), int>{};
  // Points whose whole spiral was full. A point within half a spot of one
  // has (all but a sliver at the edge of reach) the same spots, so it is
  // full too: a crowded tiny country does not walk thousands of spots per
  // person left out.
  final full = <(double, double, bool)>[];
  final near = spread / 2;
  (double, double)? spiralFrom(
    double x,
    double y, {
    bool land = true,
    int? within,
  }) {
    if (within == null) {
      for (final (fx, fy, fl) in full) {
        if (fl == land && (fx - x).abs() <= near && (fy - y).abs() <= near) {
          return null;
        }
      }
    }
    final from = (x, y, land);
    final last = within == null ? spots : math.min(spots, within);
    for (var k = nextSpot[from] ?? 0; k < last; k++) {
      final r = spread * math.sqrt(k);
      final a = k * _goldenAngle;
      final sx = x + r * math.cos(a);
      final sy = y + r * math.sin(a);
      if (free(sx, sy, land: land)) {
        nextSpot[from] = k + 1;
        return (sx, sy);
      }
    }
    nextSpot[from] = last;
    if (within == null) {
      full.add(from);
    }
    return null;
  }

  final kept = <String, (double, double)>{
    for (final f in keep?.faces ?? const <MapCrowdFace>[])
      f.user.userId: (f.offsetX, f.offsetY),
  };
  // Friends and posters still come first; within a tier, people who had a
  // spot keep it before newcomers take one.
  final ordered = [...people]
    ..sort((a, b) {
      final t = a.tier.compareTo(b.tier);
      if (t != 0) {
        return t;
      }
      final ka = kept.containsKey(a.user.userId) ? 0 : 1;
      final kb = kept.containsKey(b.user.userId) ? 0 : 1;
      if (ka != kb) {
        return ka.compareTo(kb);
      }
      return a.user.userId.compareTo(b.user.userId);
    });
  final faces = <MapCrowdFace>[];
  final origins = <(double, double)>[];
  final waiting = <FriendSearchUser>[];
  final points = [
    for (final p in ordered)
      (
        _unwrapNear(room.projection.x(p.lng), room.left, world),
        room.projection.y(p.lat),
      ),
  ];
  final gathered = _gather(points, pitch);
  for (var i = 0; i < ordered.length; i++) {
    final p = ordered[i];
    final (px, py) = points[i];
    (double, double)? spot;
    final step = kept[p.user.userId];
    if (step != null && free(px + step.$1, py + step.$2)) {
      spot = (px + step.$1, py + step.$2);
    } else {
      final (gx, gy) = gathered[i];
      spot = spiralFrom(gx, gy);
    }
    if (spot == null) {
      waiting.add(p.user);
      if (stopAtFirstMiss) {
        // The caller tries a smaller size: the rest is not needed.
        return _Laid(room, faces, waiting, null);
      }
      continue;
    }
    stand(spot.$1, spot.$2);
    origins.add((px, py));
    final (spotLat, spotLng) = room.projection.latLng(spot.$1, spot.$2);
    faces.add(
      MapCrowdFace(
        user: p.user,
        cellId: p.cellId,
        latitude: p.lat,
        longitude: p.lng,
        sizePx: size,
        offsetX: spot.$1 - px,
        offsetY: spot.$2 - py,
        spotLatitude: spotLat,
        spotLongitude: spotLng,
      ),
    );
  }

  // A country too small for any spot round its people at this size
  // (Singapore at the world view): its first person still stands, on their
  // own point or at most about a face from it (two tiny countries closer
  // than one face, Bahrain and Qatar), so a country with people is never
  // empty.
  if (faces.isEmpty && ordered.isNotEmpty) {
    final p = ordered.first;
    final px = _unwrapNear(room.projection.x(p.lng), room.left, world);
    final py = room.projection.y(p.lat);
    final spot = spiralFrom(px, py, land: false, within: _tinyStepSpots);
    if (spot != null) {
      waiting.remove(p.user);
      stand(spot.$1, spot.$2);
      origins.add((px, py));
      final (spotLat, spotLng) = room.projection.latLng(spot.$1, spot.$2);
      faces.add(
        MapCrowdFace(
          user: p.user,
          cellId: p.cellId,
          latitude: p.lat,
          longitude: p.lng,
          sizePx: size,
          offsetX: spot.$1 - px,
          offsetY: spot.$2 - py,
          spotLatitude: spotLat,
          spotLongitude: spotLng,
        ),
      );
    }
  }

  MapCrowdMarker? marker;
  if (waiting.isNotEmpty || needMarker) {
    // In a spot of its own beside the crowd (or the block's middle when it
    // has no face): it is not a person, so it may stand off the country's
    // land. With no spot at all it takes the last face's spot, never the
    // only face's.
    final (anchorLat, anchorLng) = faces.isEmpty
        ? center
        : (faces.last.latitude, faces.last.longitude);
    final (ox, oy) = faces.isEmpty
        ? (
            _unwrapNear(room.projection.x(center.$2), room.left, world),
            room.projection.y(center.$1),
          )
        : origins.last;
    final spot = spiralFrom(ox, oy, land: false);
    if (spot != null) {
      stand(spot.$1, spot.$2);
      final (spotLat, spotLng) = room.projection.latLng(spot.$1, spot.$2);
      marker = MapCrowdMarker(
        latitude: anchorLat,
        longitude: anchorLng,
        sizePx: size,
        offsetX: spot.$1 - ox,
        offsetY: spot.$2 - oy,
        spotLatitude: spotLat,
        spotLongitude: spotLng,
      );
    } else if (faces.length > 1) {
      final f = faces.removeLast();
      waiting.insert(0, f.user);
      marker = MapCrowdMarker(
        latitude: f.latitude,
        longitude: f.longitude,
        sizePx: size,
        offsetX: f.offsetX,
        offsetY: f.offsetY,
        spotLatitude: f.spotLatitude,
        spotLongitude: f.spotLongitude,
      );
    }
  }
  return _Laid(room, faces, waiting, marker);
}

/// [points] drawn closer together: people within [_gatherReach] pitches
/// of each other (chained, so a city is one group) are pulled toward their
/// group's middle by [_gatherShare] of the way, at most [_gatherMaxPull]
/// pitches. A city's crowd then stands close together round its middle
/// instead of on the loose grid of the server's snapped points, and each
/// face stays on its own person's side of it.
List<(double, double)> _gather(List<(double, double)> points, double pitch) {
  final n = points.length;
  final parent = List<int>.generate(n, (i) => i);
  int root(int i) {
    var r = i;
    while (parent[r] != r) {
      parent[r] = parent[parent[r]];
      r = parent[r];
    }
    return r;
  }

  final reach = pitch * _gatherReach;
  final reach2 = reach * reach;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final dx = points[i].$1 - points[j].$1;
      final dy = points[i].$2 - points[j].$2;
      if (dx * dx + dy * dy <= reach2) {
        parent[root(i)] = root(j);
      }
    }
  }
  final sums = <int, (double, double, int)>{};
  for (var i = 0; i < n; i++) {
    final r = root(i);
    final (sx, sy, c) = sums[r] ?? (0.0, 0.0, 0);
    sums[r] = (sx + points[i].$1, sy + points[i].$2, c + 1);
  }
  final maxPull = pitch * _gatherMaxPull;
  return [
    for (var i = 0; i < n; i++)
      () {
        final (sx, sy, c) = sums[root(i)]!;
        final (x, y) = points[i];
        if (c < 2) {
          return (x, y);
        }
        final dx = sx / c - x;
        final dy = sy / c - y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d == 0) {
          return (x, y);
        }
        final t = math.min(_gatherShare, maxPull / d);
        return (x + dx * t, y + dy * t);
      }(),
  ];
}

/// [x] moved by a world width when that brings it next to [near] (a
/// point by the date line and its cell on the other side).
double _unwrapNear(double x, double near, double world) {
  if (x - near > world / 2) {
    return x - world;
  }
  if (near - x > world / 2) {
    return x + world;
  }
  return x;
}

/// People this many face pitches apart (or chained by such steps) are one
/// group that [_gather] draws closer together.
const double _gatherReach = 2.5;

/// How far (share of the way) each person is drawn toward their group's
/// middle.
const double _gatherShare = 0.5;

/// The furthest (face pitches) anyone is drawn in.
const double _gatherMaxPull = 1.5;

/// Spiral spacing as a share of the face pitch: many candidate spots, the
/// nearest free one taken, so faces pack close round the point in a loose,
/// uneven pattern (no rows).
const double _spiralSpread = 0.3;

/// Golden angle (radians): the sunflower's turn between two spots.
const double _goldenAngle = 2.399963229728653;

/// Furthest (px) a face is drawn from its person's point: far enough to
/// fill a country round a busy city, never across the world.
const double _spiralReachPx = 420;

/// A guard on spots tried per person (zoomed-in blocks are huge).
const int _maxSpiralSpots = 6000;

/// Spiral spots within about one face of a point: how far a tiny
/// country's one face may step when its own point is taken.
const int _tinyStepSpots = 30;

/// Smallest gap (px) between two avatars.
const double _gap = MapClusterConstants.crowdGapPx;

/// Avatars already standing, by square, for overlap checks across the map
/// (the date line wraps).
class _Occupancy {
  _Occupancy(this.world)
    : _cols = math.max(1, (world / _minCell).floor()),
      _cell = world / math.max(1, (world / _minCell).floor());

  final double world;
  final int _cols;

  /// Square size: at least the biggest face plus its gap (two faces that
  /// overlap are within one square of each other), and dividing the world
  /// evenly, so the squares either side of the date line are neighbours.
  final double _cell;
  final Map<(int, int), List<(double, double, double)>> _at = {};

  static final double _minCell =
      MapClusterConstants.crowdBlockFacePx.reduce(math.max) + _gap;

  double _wrap(double x) => ((x % world) + world) % world;

  (int, int) _square(double x, double y) =>
      ((_wrap(x) / _cell).floor() % _cols, (y / _cell).floor());

  void add(double x, double y, double size) =>
      _at.putIfAbsent(_square(x, y), () => []).add((_wrap(x), y, size));

  /// An avatar of [size] with feet at ([x], [y]) keeps [gap] from all.
  bool free(double x, double y, double size, double gap) {
    final xw = _wrap(x);
    final (c, r) = _square(x, y);
    for (var dr = -1; dr <= 1; dr++) {
      for (var dc = -1; dc <= 1; dc++) {
        final there = _at[((c + dc) % _cols, r + dr)];
        if (there == null) {
          continue;
        }
        for (final (ox, oy, os) in there) {
          var dx = (ox - xw).abs();
          dx = math.min(dx, world - dx);
          final apart =
              dx >= (size + os) / 2 + gap ||
              y - size >= oy + gap ||
              oy - os >= y + gap;
          if (!apart) {
            return false;
          }
        }
      }
    }
    return true;
  }
}

class _Laid {
  _Laid(this.room, this.faces, this.waiting, this.marker);

  final MapCrowdRoom room;
  final List<MapCrowdFace> faces;
  final List<FriendSearchUser> waiting;
  final MapCrowdMarker? marker;
}

class _Box {
  const _Box(this.l, this.t, this.r, this.b);

  final double l;
  final double t;
  final double r;
  final double b;

  /// An avatar of [size] with feet at ([x], [y]) comes within [gap] of it.
  bool hits(double x, double y, double size, double gap, double world) {
    var cx = x;
    final mid = (l + r) / 2;
    if (cx - mid > world / 2) {
      cx -= world;
    } else if (mid - cx > world / 2) {
      cx += world;
    }
    return cx + size / 2 + gap > l &&
        cx - size / 2 - gap < r &&
        y + gap > t &&
        y - size - gap < b;
  }
}
