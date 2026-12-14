import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// One heading sample from the native `HeadingMonitor`.
///
/// [heading] is where the top of the phone points, in degrees clockwise from
/// true north when the platform can tell (iOS `trueHeading`, Android with a
/// known declination), otherwise from magnetic north. [accuracy] is the
/// platform's error estimate in degrees; null when it gives none.
@immutable
class DeviceHeadingSample {
  const DeviceHeadingSample({required this.heading, this.accuracy});

  final double heading;
  final double? accuracy;
}

/// Heading stream from the native `HeadingMonitor` (iOS `CLLocationManager`
/// heading, Android `TYPE_ROTATION_VECTOR`).
///
/// Native code starts its sensor when Dart listens and stops it on cancel.
/// A phone with no heading sensor sends an `UNAVAILABLE` error event.
abstract final class DeviceHeadingChannel {
  static const EventChannel _events = EventChannel(
    'xyz.brilliant.noa/heading_events',
  );

  /// Samples while listened to; null on platforms without the monitor.
  static Stream<DeviceHeadingSample>? events() {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      return null;
    }
    return _events
        .receiveBroadcastStream()
        .map(parseDeviceHeadingEvent)
        .where((s) => s != null)
        .cast<DeviceHeadingSample>();
  }
}

/// Turns one native event map into a sample, or null when it carries no
/// usable heading.
///
/// Keys: `magnetic` (degrees from magnetic north, always sent), `true`
/// (iOS true heading, null when invalid), `declination` (Android, degrees east
/// of true north, null until a location is known) and `accuracy`.
@visibleForTesting
DeviceHeadingSample? parseDeviceHeadingEvent(Object? raw) {
  if (raw is! Map) {
    return null;
  }
  final magnetic = _finite(raw['magnetic']);
  if (magnetic == null) {
    return null;
  }
  final heading = resolveDeviceHeadingDeg(
    magneticDeg: magnetic,
    trueDeg: _finite(raw['true']),
    declinationDeg: _finite(raw['declination']),
  );
  final accuracy = _finite(raw['accuracy']);
  return DeviceHeadingSample(
    heading: heading,
    accuracy: accuracy == null || accuracy < 0 ? null : accuracy,
  );
}

/// Best heading in [0, 360): the platform's true heading when valid, else
/// magnetic plus declination, else magnetic alone.
@visibleForTesting
double resolveDeviceHeadingDeg({
  required double magneticDeg,
  double? trueDeg,
  double? declinationDeg,
}) {
  final double raw;
  if (trueDeg != null && trueDeg >= 0) {
    raw = trueDeg;
  } else if (declinationDeg != null) {
    raw = magneticDeg + declinationDeg;
  } else {
    raw = magneticDeg;
  }
  return ((raw % 360) + 360) % 360;
}

double? _finite(Object? value) {
  if (value is! num) {
    return null;
  }
  final d = value.toDouble();
  if (d.isNaN || d.isInfinite) {
    return null;
  }
  return d;
}
