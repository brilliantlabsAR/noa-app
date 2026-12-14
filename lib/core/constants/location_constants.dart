import 'dart:io';

import 'package:geolocator/geolocator.dart';

/// Shared location update policy for REST, LiveKit (Noa), and map WebSocket.
abstract final class LocationConstants {
  LocationConstants._();

  /// GPS check / LiveKit publish cadence while logged in.
  static const Duration updateInterval = Duration(seconds: 60);

  /// REST location API cadence — less frequent than LiveKit; server-side location
  /// does not need conversation-grade freshness.
  static const Duration restUpdateInterval = Duration(minutes: 3);

  /// Skip waking GPS when [Geolocator.getLastKnownPosition] is newer than this.
  static const Duration lastKnownMaxAge = Duration(seconds: 90);

  /// Skip network pushes when the device has not moved meaningfully since the
  /// last successful push (filters GPS jitter).
  static const double stationaryThresholdMeters = 15.0;

  /// Map WebSocket `update.user.location` movement threshold (between jitter
  /// and city-block noise). Independent of REST/LiveKit cadences.
  static const double mapWsThresholdMeters = 30.0;

  /// Tighter threshold while walking/running for realtime map presence.
  static const double mapWsWalkingThresholdMeters = 15.0;

  /// Re-fetch local NPC / nearby list when the user moves at least this far
  /// (Local ↔ Global zoom at the same spot should not re-hit WS).
  static const double localPresenceRefetchMeters = 25.0;

  /// A non-combat NPC can start from this close. Matches the game service
  /// `npc_invite_proximity_radius_meters` (50 m on test since 2026-10-10;
  /// exit 55 m, pins at least 110 m apart).
  static const double npcEncounterReachMeters = 50.0;

  /// "Walk N m closer" aims this far inside [npcEncounterReachMeters], so GPS
  /// jitter does not leave the player standing on the edge.
  static const double npcEncounterReachMarginMeters = 2.0;

  /// A fix sent with an NPC start (or used to judge reach) must be at least
  /// this recent and this accurate. The server trusts sent coordinates over
  /// its own dwell state, so an old or coarse fix could refuse a player who
  /// is standing at the NPC; without one, the server falls back to dwell.
  static const Duration npcReachFixMaxAge = Duration(seconds: 30);
  static const double npcReachFixMaxAccuracyMeters = 20.0;

  /// A player NPC made on "me" is pinned exactly at the fix sent with the
  /// create request. A cached fix older or coarser than this is replaced by
  /// a new best-accuracy fix first.
  static const Duration npcCreateFixMaxAge = Duration(seconds: 30);
  static const double npcCreateFixMaxAccuracyMeters = 50.0;

  /// Periodic ticks — low accuracy, no fresh GPS fix when cached is enough.
  static LocationSettings periodicGpsSettings() =>
      _settings(accuracy: LocationAccuracy.low);

  /// Immediate / first tick — slightly higher accuracy.
  static LocationSettings freshGpsSettings() =>
      _settings(accuracy: LocationAccuracy.medium);

  /// One-shot fix for pinning something where the user stands.
  static LocationSettings preciseGpsSettings() =>
      _settings(accuracy: LocationAccuracy.bestForNavigation);

  static LocationSettings _settings({required LocationAccuracy accuracy}) {
    const timeLimit = Duration(seconds: 8);

    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: accuracy,
        intervalDuration: updateInterval,
        timeLimit: timeLimit,
      );
    }

    // When-In-Use only — never request background GPS updates.
    return AppleSettings(
      accuracy: accuracy,
      timeLimit: timeLimit,
      pauseLocationUpdatesAutomatically: false,
      allowBackgroundLocationUpdates: false,
      showBackgroundLocationIndicator: false,
    );
  }
}
