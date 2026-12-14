import 'dart:math' as math;
import 'dart:ui';

/// World (Global) map fling: the momentum glide after a one-finger swipe, and
/// the cluster / pin that should take the glide when one sits near where it
/// would stop. Pure screen math — callers project to screen.
abstract final class WorldPanSnapTarget {
  WorldPanSnapTarget._();

  /// Apple's normal scroll deceleration: speed keeps this share per ms.
  static const double decelerationPerMs = 0.998;

  /// Below this lift speed the map stays where the finger left it. Not below
  /// the stop speed, or a glide would start and end on its first frame.
  static const double flingMinSpeedPxPerSec = 60;

  /// The glide ends once it slows below this (~1 px per frame).
  static const double flingStopSpeedPxPerSec = 60;

  /// Slower lifts glide but never snap.
  static const double snapMinSpeedPxPerSec = 350;

  /// A candidate this close to the centre is already centred.
  static const double centredRadiusPx = 24;

  /// Seconds a glide's speed takes to fall by 1/e (~0.5 s).
  static final double timeConstantSec =
      -1 / (1000 * math.log(decelerationPerMs));

  /// How far the content travels on screen before the glide stops.
  static Offset glideDistance(Offset fingerVelocity) =>
      fingerVelocity * timeConstantSec;

  /// Velocity after [elapsedMs] of glide.
  static Offset decay(Offset velocity, double elapsedMs) =>
      velocity * math.pow(decelerationPerMs, elapsedMs).toDouble();

  /// Index into [candidates] to land on instead of the plain fling, or null.
  ///
  /// The point now at `centre - glideDistance` is where the camera would
  /// settle; the candidate nearest that landing point, within [snapRadiusPx],
  /// wins. Land on it with [landingVelocity] — the same glide, aimed.
  static int? pick({
    required Offset centre,
    required Offset fingerVelocity,
    required List<Offset> candidates,
    required double snapRadiusPx,
    double minSpeed = snapMinSpeedPxPerSec,
    double centredRadius = centredRadiusPx,
  }) {
    if (fingerVelocity.distance < minSpeed || candidates.isEmpty) {
      return null;
    }
    final landing = centre - glideDistance(fingerVelocity);
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < candidates.length; i++) {
      final p = candidates[i];
      if (!p.dx.isFinite || !p.dy.isFinite) {
        continue;
      }
      if ((p - centre).distance <= centredRadius) {
        continue;
      }
      final distance = (p - landing).distance;
      if (distance > snapRadiusPx) {
        continue;
      }
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  /// Finger velocity whose glide brings the content point now at
  /// [candidate] to [centre]: the snap is a plain fling with its end moved.
  static Offset landingVelocity({
    required Offset centre,
    required Offset candidate,
  }) => (centre - candidate) / timeConstantSec;
}
