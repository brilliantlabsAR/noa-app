import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:noa/features/world/utils/map_compass_heading.dart';

/// Turns the Local camera toward the compass heading smoothly: one camera
/// move per screen frame, easing in and capped in speed.
///
/// The compass hands over a new target up to ~15 times a second. Starting a
/// short camera animation for each one cancelled the last half-way, so the
/// map turned in starts and stops, and a big heading change went through in
/// one leap. Here the target only moves; the shown bearing follows it every
/// frame ([step]).
class MapBearingFollower {
  MapBearingFollower({
    required TickerProvider vsync,
    required this.onFrame,
    required this.onSettled,
  }) {
    _ticker = vsync.createTicker(_tick);
  }

  /// Seconds to cover ~63% of the remaining turn: higher is calmer but
  /// trails the phone (it kept turning after the phone stopped at 0.16).
  static const double easeSeconds = 0.05;

  /// Fastest the map turns, degrees per second: only a sudden sensor jump
  /// reaches it; a real turn is never held back (a low cap made the map
  /// fall behind and race to catch up when the phone stopped).
  static const double maxDegPerSecond = 720;

  /// Closer than this the turn is done.
  static const double settleDeg = 0.1;

  /// Called every frame with the bearing to show. Return false to stop
  /// following (the camera is busy with something else).
  final bool Function(double bearing) onFrame;

  /// Called once the shown bearing has reached the target.
  final void Function(double bearing) onSettled;

  late final Ticker _ticker;
  double? _shown;
  double _target = 0;
  Duration? _lastElapsed;

  bool get isTurning => _ticker.isActive;

  /// Turns toward [target], starting from [from] (the camera's bearing now)
  /// when not already turning.
  void follow(double target, {required double from}) {
    _target = _wrap(target);
    if (_ticker.isActive) {
      return;
    }
    _shown = _wrap(from);
    _lastElapsed = null;
    _ticker.start();
  }

  void stop() {
    if (_ticker.isActive) {
      _ticker.stop();
    }
    _lastElapsed = null;
  }

  void dispose() {
    _ticker.dispose();
  }

  void _tick(Duration elapsed) {
    final last = _lastElapsed;
    _lastElapsed = elapsed;
    final shown = _shown;
    if (shown == null) {
      stop();
      return;
    }
    // First frame: no time has passed yet.
    final dt = last == null ? 1 / 60 : (elapsed - last).inMicroseconds / 1e6;
    final next = step(shown: shown, target: _target, dtSeconds: dt);
    _shown = next;
    final done = mapCompassShortestDeltaDeg(next, _target).abs() < settleDeg;
    if (!onFrame(done ? _target : next)) {
      stop();
      return;
    }
    if (done) {
      _shown = _target;
      stop();
      onSettled(_target);
    }
  }

  /// One frame of the turn: eases toward [target] along the shortest arc,
  /// never faster than [maxDegPerSecond].
  static double step({
    required double shown,
    required double target,
    required double dtSeconds,
  }) {
    final dt = dtSeconds.clamp(0.0, 0.1);
    final delta = mapCompassShortestDeltaDeg(shown, target);
    final eased = delta * (1 - math.exp(-dt / easeSeconds));
    final cap = maxDegPerSecond * dt;
    return _wrap(shown + eased.clamp(-cap, cap));
  }

  static double _wrap(double deg) => ((deg % 360) + 360) % 360;
}
