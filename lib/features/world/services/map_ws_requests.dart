import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';

/// Builds a unique [RealtimePayloadKeys.clientRequestId] for map WS calls.
String newMapClientRequestId() {
  final rng = Random();
  return '${DateTime.now().microsecondsSinceEpoch}_${rng.nextInt(1 << 32)}';
}

/// Resolves WS `map` mode from discrete zoom level only.
///
/// Local → local placements/NPCs; World → global users/clusters.
String resolveRealtimeMapMode({required MapZoomLevel zoomLevel}) {
  return zoomLevel == MapZoomLevel.global
      ? RealtimeMapModes.global
      : RealtimeMapModes.local;
}

String resolveRealtimeMapModeFromRef(Ref ref) {
  return resolveRealtimeMapMode(
    zoomLevel: ref.read(mapZoomLevelNotifierProvider),
  );
}

/// Outbound payload builders for map WebSocket client events.
abstract final class MapWsRequests {
  MapWsRequests._();

  static Map<String, dynamic> _location(double latitude, double longitude) {
    return {'latitude': latitude, 'longitude': longitude};
  }

  /// `update.user.location` — omit user_id (JWT). Always lat/lng pair as above.
  ///
  /// No [clientRequestId] is sent intentionally: the server echoes whatever id
  /// it receives in the `npc_data_and_nearby_users_data` response, and
  /// [MapPresenceNotifier.handleLocalPlacements] treats a mismatched id as
  /// "stale from a previous list request" — causing every location-push
  /// response to be silently dropped after the first `update.users.list` runs.
  static Map<String, dynamic> updateUserLocation({
    required String mapMode,
    required double latitude,
    required double longitude,
  }) {
    const type = RealtimeClientTypes.updateUserLocation;
    return {
      RealtimePayloadKeys.type: type,
      RealtimePayloadKeys.event: type,
      RealtimePayloadKeys.map: mapMode,
      RealtimePayloadKeys.location: _location(latitude, longitude),
    };
  }

  /// `activity.finished` — [trigger] is `conversation` or `capture` only
  /// (story is raised server-side). Location is optional; the server falls
  /// back to the last one it stored.
  static Map<String, dynamic> activityFinished({
    required String trigger,
    required String clientRequestId,
    double? latitude,
    double? longitude,
  }) {
    const type = RealtimeClientTypes.activityFinished;
    return {
      RealtimePayloadKeys.type: type,
      RealtimePayloadKeys.event: type,
      'trigger': trigger,
      if (latitude != null && longitude != null)
        RealtimePayloadKeys.location: _location(latitude, longitude),
      RealtimePayloadKeys.clientRequestId: clientRequestId,
    };
  }

  /// Global `update.users.list` with viewport bounds.
  static Map<String, dynamic> updateUsersListGlobal({
    required Map<String, double> viewport,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  }) {
    const type = RealtimeClientTypes.updateUsersList;
    return {
      RealtimePayloadKeys.type: type,
      RealtimePayloadKeys.event: type,
      RealtimePayloadKeys.map: RealtimeMapModes.global,
      RealtimePayloadKeys.viewport: viewport,
      RealtimePayloadKeys.location: _location(latitude, longitude),
      RealtimePayloadKeys.clientRequestId: clientRequestId,
    };
  }

  /// Local `update.users.list` — nearby users + NPC placements.
  ///
  /// [viewport] is the same min/max Lat/Lng + zoom shape as Global; the
  /// game-service places 0–3 NPCs inside it (≥ 60 m apart, one 30–35 m from
  /// the user) and reuses the batch while every pin stays inside. Servers
  /// that ignore the key fall back to point + radius placement.
  static Map<String, dynamic> updateUsersListLocal({
    required Map<String, double> viewport,
    required double latitude,
    required double longitude,
    required String clientRequestId,
  }) {
    const type = RealtimeClientTypes.updateUsersList;
    return {
      RealtimePayloadKeys.type: type,
      RealtimePayloadKeys.event: type,
      RealtimePayloadKeys.map: RealtimeMapModes.local,
      RealtimePayloadKeys.viewport: viewport,
      RealtimePayloadKeys.location: _location(latitude, longitude),
      RealtimePayloadKeys.clientRequestId: clientRequestId,
    };
  }

  /// `map.view.keepalive` / `map.view.closed` ([type]) for the [map] mode.
  static Map<String, dynamic> mapView(String type, String map) {
    return {
      RealtimePayloadKeys.type: type,
      RealtimePayloadKeys.event: type,
      RealtimePayloadKeys.map: map,
    };
  }

  /// HTTP enqueue body for `/api/game/map/*`.
  ///
  /// NoaAPI derives `event` and identity from the path + JWT. Sending
  /// `user_id` / `userId` / `event` is rejected when they do not match.
  static Map<String, dynamic> httpEnqueueBody(Map<String, dynamic> wsPayload) {
    final body = Map<String, dynamic>.from(wsPayload);
    body.remove(RealtimePayloadKeys.type);
    body.remove(RealtimePayloadKeys.event);
    body.remove('user_id');
    body.remove('userId');
    return body;
  }

  /// Convert n/e/w/s bbox to the API viewport shape.
  static Map<String, double> viewportFromNewsBbox({
    required double n,
    required double e,
    required double w,
    required double s,
    required double zoom,
  }) {
    return MapViewportConstants.viewportFromBbox(
      n: n,
      e: e,
      w: w,
      s: s,
      zoom: zoom,
    );
  }
}
