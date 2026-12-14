import 'dart:math' as math;

import 'package:noa/features/world/services/friend_service.dart';

/// Local map: people or NPCs away from you standing on (nearly) the same
/// spot would be drawn on top of each other. Each such pile is lined up side
/// by side around its own centre, left to right in the order they stand on
/// screen, with a screen-pixel x offset (the hit tests and the face rect add
/// it). Paint only: positions are untouched.
///
/// Those standing in a place round you ([fixedIds]) never move, but nobody
/// is drawn on them either: someone just outside the circle, in line with a
/// place, steps aside (with their whole pile).
///
/// "On screen" includes the compass heading and the map's tilt, so the
/// offsets are recomputed when the map turns.
abstract final class LocalStackFan {
  /// Closer than this on screen and two sprites read as one pile.
  static const double overlapPx = 44;

  /// Gap between the feet of lined-up neighbours.
  static const double stepPx = 58;

  /// A bigger pile lines up this many; the rest stay at its centre.
  static const int maxFanned = 4;

  static const double _metersPerDeg = 111320;
  static const double _earthCircumferenceM = 40075016.686;

  /// Screen x offset by user id for everyone moved (none for those standing
  /// clear). [skipIds] (you) are left out. [fixedIds] (those in a place
  /// round you) never move but are stepped around. Empty without a zoom.
  static Map<String, double> offsets({
    required List<FriendLocation> friends,
    required double? zoom,
    Set<String> skipIds = const {},
    Set<String> fixedIds = const {},
    double cameraBearingDeg = 0,
    double pitchDeg = 0,
  }) {
    if (zoom == null || !zoom.isFinite || friends.length < 2) {
      return const {};
    }
    final people = <FriendLocation>[];
    final fixed = <FriendLocation>[];
    final seen = <String>{};
    for (final f in friends) {
      if (f.userId.isNotEmpty &&
          !skipIds.contains(f.userId) &&
          f.latitude.isFinite &&
          f.longitude.isFinite &&
          seen.add(f.userId)) {
        (fixedIds.contains(f.userId) ? fixed : people).add(f);
      }
    }
    if (people.isEmpty || (people.length < 2 && fixed.isEmpty)) {
      return const {};
    }
    final ref = people.first;
    final cosLat = math
        .cos(ref.latitude * math.pi / 180)
        .abs()
        .clamp(0.01, 1.0);
    final metersPerPx =
        _earthCircumferenceM *
        cosLat /
        (512 * math.pow(2.0, zoom.clamp(0.0, 22.0)));
    final bearing = cameraBearingDeg * math.pi / 180;
    final cosPitch = math.cos(pitchDeg.clamp(0.0, 85.0) * math.pi / 180);

    // Where one stands on screen, in px from the first.
    (double, double) onScreen(FriendLocation p) {
      final east = (p.longitude - ref.longitude) * _metersPerDeg * cosLat;
      final north = (p.latitude - ref.latitude) * _metersPerDeg;
      final across = east * math.cos(bearing) - north * math.sin(bearing);
      final along = north * math.cos(bearing) + east * math.sin(bearing);
      return (across / metersPerPx, along * cosPitch / metersPerPx);
    }

    final xs = <double>[];
    final ys = <double>[];
    for (final p in people) {
      final (x, y) = onScreen(p);
      xs.add(x);
      ys.add(y);
    }

    // Piles: anyone within [overlapPx] of anyone already in it (a chain A–B–C
    // is one pile, not A–B and C).
    final pileOf = List<int>.generate(people.length, (i) => i);
    int find(int i) {
      while (pileOf[i] != i) {
        pileOf[i] = pileOf[pileOf[i]];
        i = pileOf[i];
      }
      return i;
    }

    for (var i = 0; i < people.length; i++) {
      for (var j = i + 1; j < people.length; j++) {
        final dx = xs[i] - xs[j];
        final dy = ys[i] - ys[j];
        if (dx * dx + dy * dy < overlapPx * overlapPx) {
          pileOf[find(i)] = find(j);
        }
      }
    }
    final piles = <int, List<int>>{};
    for (var i = 0; i < people.length; i++) {
      (piles[find(i)] ??= []).add(i);
    }

    // Each one's x after lining up (where it is drawn).
    final drawnX = List<double>.of(xs);
    for (final members in piles.values) {
      if (members.length < 2) {
        continue;
      }
      // Left to right as they stand; the id settles a tie, so the same pile
      // always lines up the same way.
      members.sort((a, b) {
        final byX = xs[a].compareTo(xs[b]);
        return byX != 0 ? byX : people[a].userId.compareTo(people[b].userId);
      });
      final centre =
          members.map((i) => xs[i]).reduce((a, b) => a + b) / members.length;
      final fanned = math.min(members.length, maxFanned);
      for (var k = 0; k < members.length; k++) {
        drawnX[members[k]] = k < fanned
            ? centre + (k - (fanned - 1) / 2) * stepPx
            : centre;
      }
    }

    if (fixed.isNotEmpty) {
      final fixedAt = [for (final f in fixed) onScreen(f)];
      for (final members in piles.values) {
        _stepAside(members, drawnX, ys, fixedAt);
      }
    }

    // Everyone in a pile (0 for one left at its centre), and anyone who
    // stepped aside.
    final out = <String, double>{};
    for (final members in piles.values) {
      for (final i in members) {
        final shift = drawnX[i] - xs[i];
        if (members.length > 1 || shift != 0) {
          out[people[i].userId] = shift;
        }
      }
    }
    return out;
  }

  /// Moves a whole pile sideways until none of it touches a fixed one,
  /// away from the one it touches (right on a tie). Bounded: a move can
  /// reach the next fixed one, never more often than there are of them.
  static void _stepAside(
    List<int> members,
    List<double> drawnX,
    List<double> ys,
    List<(double, double)> fixedAt,
  ) {
    for (var round = 0; round <= fixedAt.length; round++) {
      double? shift;
      for (final (fx, fy) in fixedAt) {
        final touching = [
          for (final i in members)
            if (_touches(drawnX[i] - fx, ys[i] - fy)) i,
        ];
        if (touching.isEmpty) {
          continue;
        }
        final centre =
            members.map((i) => drawnX[i]).reduce((a, b) => a + b) /
            members.length;
        if (centre >= fx) {
          final lowest = touching.map((i) => drawnX[i]).reduce(math.min);
          shift = fx + stepPx - lowest;
        } else {
          final highest = touching.map((i) => drawnX[i]).reduce(math.max);
          shift = fx - stepPx - highest;
        }
        break;
      }
      if (shift == null) {
        return;
      }
      for (final i in members) {
        drawnX[i] += shift;
      }
    }
  }

  static bool _touches(double dx, double dy) =>
      dx * dx + dy * dy < overlapPx * overlapPx;
}
