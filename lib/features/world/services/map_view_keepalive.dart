import 'dart:async';

import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';

/// Keeps the server's record of the open map (Global or Local) alive, so
/// live `post_new` / `post_expired` and `map.users.changed` keep coming while
/// the map sits still.
///
/// A list request registers the view for 120 s; a keepalive every
/// [MapViewportConstants.mapViewKeepaliveInterval] renews it (it never
/// creates one). Leaving the map, switching Global/Local or going to the
/// background sends `map.view.closed` for the old one.
class MapViewKeepalive {
  MapViewKeepalive({required this.send, Duration? interval})
    : _interval = interval ?? MapViewportConstants.mapViewKeepaliveInterval;

  /// Writes to the socket now; false when it could not.
  final bool Function(Map<String, dynamic> payload) send;
  final Duration _interval;

  String? _open;
  Timer? _timer;

  /// The map mode open now, or null.
  String? get openMap => _open;

  /// [map] is the mode on screen; [open] is false when the map is not.
  void update({required bool open, required String map}) {
    final next = open ? map : null;
    if (next == _open) {
      return;
    }
    final closing = _open;
    _timer?.cancel();
    _timer = null;
    _open = next;
    if (closing != null) {
      send(MapWsRequests.mapView(RealtimeClientTypes.mapViewClosed, closing));
    }
    if (next == null) {
      return;
    }
    _timer = Timer.periodic(_interval, (_) {
      send(MapWsRequests.mapView(RealtimeClientTypes.mapViewKeepalive, next));
    });
  }

  /// Logout / dispose: stop without telling the server (the view lapses).
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _open = null;
  }
}
