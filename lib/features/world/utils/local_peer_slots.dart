import 'dart:math' as math;

import 'package:logging/logging.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_coincident_groups.dart';

final _log = Logger('LocalPeerSlots');

/// Local map: people and NPCs standing closer to you than [radiusPx] on
/// screen would be drawn on top of, or under, your avatar. Each of them
/// stands in one of [slotCount] places on a circle round you instead: the
/// free place nearest their real direction when they come in, kept until
/// they leave the circle or end up clearly on the other side of you
/// ([_switchBeyondDeg], [_switchFromMeters]). Each one is nudged a little off
/// its place ([scatterOf]) so it looks scattered. The places are fixed compass
/// directions, so turning the map turns them with it and only the drawing
/// order changes.
///
/// Paint only. [realOf] gives back the real position for cards, distance
/// and "See on map". More than [slotCount] near you: the rest are not
/// drawn and counted in [hidden] ("+N", which lists [near]).
class LocalPeerSlots {
  static const int slotCount = 6;

  /// Circle radius on screen: clear of a peer beside the 240 px self sprite
  /// (whose figure is narrower than its box), and at least one peer apart
  /// so neighbouring places do not overlap each other.
  static const double radiusPx = 130;

  /// Each one stands a little nearer or further than [radiusPx] and a little
  /// off its place's exact direction, so the circle reads as a loose scatter
  /// rather than a ring. Neighbours nudged toward each other stay
  /// 60 − 2 × [_scatterDeg] apart, which still clears them at this radius.
  static const double _scatterDeg = 12;
  static const double _scatterMinScale = 0.92;
  static const double _scatterMaxScale = 1.15;

  /// The farthest anyone in a place is drawn from you.
  static const double outerRadiusPx = radiusPx * _scatterMaxScale;

  /// Once in a place, kept until this much further out, so someone at the
  /// edge does not flick between their own spot and the circle.
  static const double _releaseFactor = 1.25;

  /// A held place is given up only when the real direction is more than
  /// this far from it (walked past them: they are now behind you).
  static const double _switchBeyondDeg = 90;

  /// ...and only from this far away: nearer, phone GPS error (5–10 m)
  /// makes the direction noise, so the place never changes.
  static const double _switchFromMeters = 10;

  /// Closer than this, a direction means nothing (the same GPS point).
  static const double _sameSpotMeters = 1;

  /// Where someone on your exact spot goes first: south, below you on a
  /// north-up map.
  static const double _sameSpotDeg = 180;

  static const double _slotStepDeg = 360 / slotCount;
  static const double _metersPerDeg = 111320;
  static const double _earthCircumferenceM = 40075016.686;

  final Map<String, int> _slotById = {};
  final Map<String, FriendLocation> _realById = {};

  List<FriendLocation>? _lastIn;
  double? _lastLat;
  double? _lastLng;
  double? _lastZoom;
  List<FriendLocation> _lastOut = const [];

  List<FriendLocation> _near = const [];
  Set<String> _slotted = const {};
  int _hidden = 0;
  double? _centerLat;
  double? _centerLng;

  /// The real (unmoved) row for a painted one.
  FriendLocation realOf(FriendLocation painted) =>
      _realById[painted.userId] ?? painted;

  /// Everyone inside the circle (in a place or past [slotCount]), real
  /// rows, nearest first: the "+N" list.
  List<FriendLocation> get near => _near;

  /// Ids standing in a place now (drawn in depth order with your avatar).
  Set<String> get slotted => _slotted;

  /// Inside the circle but past [slotCount]: not drawn, counted in "+N".
  int get hidden => _hidden;

  /// The circle's centre, null when nobody was placed.
  ({double lat, double lng})? get center {
    final lat = _centerLat;
    final lng = _centerLng;
    return lat == null || lng == null ? null : (lat: lat, lng: lng);
  }

  /// Cell id of the "+N" beside the circle. Synthetic, so its list is
  /// [near] alone and never asks the server for a page.
  static const String pileCellId =
      '${MapPresenceCluster.syntheticCellPrefix}local';

  /// Everyone inside the circle as a pile for the "+N" list; null while
  /// nobody is hidden (no "+N" drawn).
  MapPresenceCluster? get pile {
    final c = center;
    if (_hidden <= 0 || c == null) {
      return null;
    }
    final members = [
      for (final f in _near) MapCoincidentGroups.toSearchUser(f),
    ];
    return MapPresenceCluster(
      cellId: pileCellId,
      count: members.length,
      latitude: c.lat,
      longitude: c.lng,
      representatives: members.take(slotCount).toList(growable: false),
      knownMembers: List.unmodifiable(members),
    );
  }

  /// Forgets every place (Global, sign-out): the next [place] starts fresh.
  void clear() {
    _slotById.clear();
    _realById.clear();
    _lastIn = null;
    _lastOut = const [];
    _reset();
  }

  void _reset() {
    _near = const [];
    _slotted = const {};
    _hidden = 0;
    _centerLat = null;
    _centerLng = null;
  }

  /// [friends] with those near the centre moved onto the circle. The centre
  /// is your own row in [friends] (where your avatar is drawn), else
  /// [viewerLat] / [viewerLng]. Nothing moves without a centre or [zoom].
  /// The same inputs as last time return the last answer.
  ///
  /// [keepIds] (the tapped pin, a searched one) get a place first and are
  /// never hidden behind "+N". [pitchDeg] with [cameraBearingDeg]: the map
  /// is tilted, so up/down on screen is shortened; "near" and the circle are
  /// measured on screen, so the places in front of and behind you sit as far
  /// out as the ones beside you.
  List<FriendLocation> place({
    required List<FriendLocation> friends,
    required String selfUserId,
    required double? viewerLat,
    required double? viewerLng,
    required double? zoom,
    Set<String> keepIds = const {},
    double? cameraBearingDeg,
    double pitchDeg = 0,
  }) {
    final selfId = selfUserId.trim();
    FriendLocation? self;
    if (selfId.isNotEmpty) {
      for (final f in friends) {
        if (f.userId == selfId) {
          self = f;
          break;
        }
      }
    }
    final lat = self?.latitude ?? viewerLat;
    final lng = self?.longitude ?? viewerLng;
    // Only a tilted map needs the bearing; untilted, turning changes nothing.
    final bearing = pitchDeg > 0 ? cameraBearingDeg : null;
    if (identical(friends, _lastIn) &&
        lat == _lastLat &&
        lng == _lastLng &&
        zoom == _lastZoom &&
        bearing == _lastBearing &&
        pitchDeg == _lastPitch &&
        _sameIds(keepIds, _lastKeep)) {
      return _lastOut;
    }
    _lastIn = friends;
    _lastLat = lat;
    _lastLng = lng;
    _lastZoom = zoom;
    _lastBearing = bearing;
    _lastPitch = pitchDeg;
    _lastKeep = keepIds;
    _lastOut = _compute(
      friends,
      selfId,
      lat,
      lng,
      zoom,
      keepIds,
      bearing == null ? null : _View(bearing, pitchDeg),
    );
    return _lastOut;
  }

  double? _lastBearing;
  double _lastPitch = 0;
  Set<String> _lastKeep = const {};

  static bool _sameIds(Set<String> a, Set<String> b) =>
      identical(a, b) || (a.length == b.length && a.containsAll(b));

  List<FriendLocation> _compute(
    List<FriendLocation> friends,
    String selfId,
    double? lat,
    double? lng,
    double? zoom,
    Set<String> keepIds,
    _View? view,
  ) {
    _realById.clear();
    _reset();
    if (friends.isEmpty ||
        lat == null ||
        lng == null ||
        zoom == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        !zoom.isFinite) {
      _slotById.clear();
      return friends;
    }
    final cosLat = math.cos(lat * math.pi / 180).abs().clamp(0.01, 1.0);
    // Web-Mercator metres per screen px at this zoom (512 px tiles).
    final metersPerPx =
        _earthCircumferenceM *
        cosLat /
        (512 * math.pow(2.0, zoom.clamp(0.0, 22.0)));
    final radiusM = radiusPx * metersPerPx;

    final near = <_Near>[];
    final seen = <String>{};
    for (final f in friends) {
      final id = f.userId;
      if (id.isEmpty ||
          id == selfId ||
          !f.latitude.isFinite ||
          !f.longitude.isFinite ||
          !seen.add(id)) {
        continue;
      }
      final east = (f.longitude - lng) * _metersPerDeg * cosLat;
      final north = (f.latitude - lat) * _metersPerDeg;
      final meters = math.sqrt(east * east + north * north);
      final limit = _slotById.containsKey(id)
          ? radiusM * _releaseFactor
          : radiusM;
      // Near = close on screen: on a tilted map someone straight ahead is
      // drawn nearer your feet than their metres say.
      final onScreen = view?.screenMeters(east, north) ?? meters;
      if (onScreen >= limit) {
        continue;
      }
      final bearing = meters < _sameSpotMeters
          ? null
          : (math.atan2(east, north) * 180 / math.pi + 360) % 360;
      near.add(_Near(f, meters, bearing));
    }
    if (near.isEmpty) {
      _slotById.clear();
      return friends;
    }
    // Nearest first; the id breaks ties so the same people always get the
    // same places.
    near.sort((a, b) {
      final byDistance = a.meters.compareTo(b.meters);
      return byDistance != 0 ? byDistance : a.id.compareTo(b.id);
    });

    final taken = List<bool>.filled(slotCount, false);
    final next = <String, int>{};
    // A place is kept until its holder leaves the circle, unless they are
    // clearly on the other side of you now; GPS jitter never moves them.
    for (final p in near) {
      final prev = _slotById[p.id];
      if (prev == null || taken[prev]) {
        continue;
      }
      final bearing = p.bearing;
      if (bearing != null &&
          p.meters >= _switchFromMeters &&
          _gapDeg(bearing, prev * _slotStepDeg) > _switchBeyondDeg) {
        continue;
      }
      taken[prev] = true;
      next[p.id] = prev;
    }
    // Newcomers: the free place nearest their direction; the tapped or
    // searched one first, so it is never the one left over.
    final newcomers = [
      for (final p in near)
        if (keepIds.contains(p.id)) p,
      for (final p in near)
        if (!keepIds.contains(p.id)) p,
    ];
    for (final p in newcomers) {
      if (next.containsKey(p.id)) {
        continue;
      }
      final want = p.bearing ?? _sameSpotDeg;
      int? best;
      var bestGap = double.infinity;
      for (var i = 0; i < slotCount; i++) {
        if (taken[i]) {
          continue;
        }
        final gap = _gapDeg(want, i * _slotStepDeg);
        if (gap < bestGap) {
          bestGap = gap;
          best = i;
        }
      }
      if (best == null) {
        // All six taken: the rest wait behind "+N".
        continue;
      }
      taken[best] = true;
      next[p.id] = best;
      final prev = _slotById[p.id];
      if (prev != null && prev != best) {
        _log.info(
          'switch ${p.id}: place $prev → $best '
          '(${p.meters.toStringAsFixed(0)} m, '
          '${p.bearing?.toStringAsFixed(0) ?? '-'}°)',
        );
      }
    }
    _slotById
      ..clear()
      ..addAll(next);
    // Past the six places: not drawn here, counted in "+N" instead. A kept
    // one (tapped / searched) that found no place stays at its own spot.
    final overflow = <String>{
      for (final p in near)
        if (!next.containsKey(p.id) && !keepIds.contains(p.id)) p.id,
    };
    _near = List.unmodifiable([for (final p in near) p.friend]);
    _slotted = Set.unmodifiable(next.keys);
    _hidden = overflow.length;
    _centerLat = lat;
    _centerLng = lng;

    return [
      for (final f in friends)
        if (next[f.userId] case final slot?)
          _moved(f, slot, lat, lng, radiusM, cosLat, view)
        else if (!overflow.contains(f.userId))
          f,
    ];
  }

  FriendLocation _moved(
    FriendLocation f,
    int slot,
    double lat,
    double lng,
    double radiusM,
    double cosLat,
    _View? view,
  ) {
    _realById[f.userId] = f;
    final scatter = scatterOf(f.userId);
    final deg = slot * _slotStepDeg + scatter.deg;
    final rad = deg * math.pi / 180;
    // Out to where it is its own radius away on screen, tilt included.
    final r = radiusM * scatter.scale / (view?.shortening(deg) ?? 1);
    return f.movedTo(
      lat: lat + r * math.cos(rad) / _metersPerDeg,
      lng: lng + r * math.sin(rad) / (_metersPerDeg * cosLat),
    );
  }

  /// The nudge off a place for [id]: degrees and a radius factor. Fixed per
  /// id (its own hash, the same on every launch), so nobody jitters.
  static ({double deg, double scale}) scatterOf(String id) {
    // FNV-1a, 32-bit.
    var h = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0xffffffff;
    }
    // Final mix so ids differing only at the end still spread out.
    h ^= h >> 16;
    h = (h * 0x85ebca6b) & 0xffffffff;
    h ^= h >> 13;
    h = (h * 0xc2b2ae35) & 0xffffffff;
    h ^= h >> 16;
    final a = (h & 0xffff) / 0xffff;
    final b = (h >> 16) / 0xffff;
    return (
      deg: (a * 2 - 1) * _scatterDeg,
      scale: _scatterMinScale + b * (_scatterMaxScale - _scatterMinScale),
    );
  }

  /// Smallest angle between two compass directions, 0–180.
  static double _gapDeg(double a, double b) {
    final d = (a - b).abs() % 360;
    return d > 180 ? 360 - d : d;
  }
}

class _Near {
  const _Near(this.friend, this.meters, this.bearing);

  final FriendLocation friend;
  final double meters;

  String get id => friend.userId;

  /// Compass degrees from the centre; null on the same spot.
  final double? bearing;
}

/// The camera's heading and tilt: how much a ground distance in a given
/// direction is shortened on screen.
class _View {
  _View(this.bearingDeg, double pitchDeg)
    : _cosPitch = math.cos(pitchDeg.clamp(0.0, 85.0) * math.pi / 180);

  final double bearingDeg;
  final double _cosPitch;

  /// 1 beside you, down to cos(pitch) straight ahead or behind (never
  /// below 0.25, so a near-vertical tilt cannot throw a place far off).
  double shortening(double directionDeg) {
    final phi = (directionDeg - bearingDeg) * math.pi / 180;
    final across = math.sin(phi);
    final along = math.cos(phi) * _cosPitch;
    return math.sqrt(across * across + along * along).clamp(0.25, 1.0);
  }

  /// [east] / [north] metres as drawn: the along-view part shortened.
  double screenMeters(double east, double north) {
    final rad = bearingDeg * math.pi / 180;
    final along = north * math.cos(rad) + east * math.sin(rad);
    final across = east * math.cos(rad) - north * math.sin(rad);
    final a = along * _cosPitch;
    return math.sqrt(across * across + a * a);
  }
}
