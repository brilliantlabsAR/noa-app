import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/api/repositories/game_map_repository.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/features/world/services/map_ws_requests.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';

final _log = Logger('MapRealtimeTransport');

/// Sends map list / location / activity events over WS when the socket can
/// take them now, otherwise HTTP-enqueues the same Kafka job at once
/// (`POST /api/game/map/*`).
final mapRealtimeTransportProvider = Provider<MapRealtimeTransport>((ref) {
  return MapRealtimeTransport(ref);
});

class MapRealtimeTransport {
  MapRealtimeTransport(this._ref);

  final Ref _ref;

  /// Written to a live socket now. False when the socket is not ready
  /// (connecting, background-paused) or the write failed: then the caller
  /// uses HTTP enqueue at once instead of waiting for a reconnect (after a
  /// resume that wait was 1–2 s), and the socket does not send it too.
  bool _sentOverSocket(Map<String, dynamic> wsPayload) => _ref
      .read(realtimeConnectionServiceProvider.notifier)
      .sendJsonNow(wsPayload);

  /// `update.users.list` — global viewport or local nearby + NPCs.
  void sendUsersList(Map<String, dynamic> wsPayload) {
    if (_sentOverSocket(wsPayload)) {
      return;
    }
    final requestId = wsPayload[RealtimePayloadKeys.clientRequestId];
    _log.info(
      'WS not ready — HTTP POST ${ApiEndpoints.gameMapUsers} '
      'id=$requestId',
    );
    unawaited(
      _enqueue(
        () => _ref
            .read(gameMapRepositoryProvider)
            .enqueueUsersList(MapWsRequests.httpEnqueueBody(wsPayload)),
      ),
    );
  }

  /// `update.user.location` — omit clientRequestId so local npc_data is
  /// not dropped as a stale list response.
  void sendUserLocation(Map<String, dynamic> wsPayload) {
    if (_sentOverSocket(wsPayload)) {
      return;
    }
    _log.info('WS not ready — HTTP POST ${ApiEndpoints.gameMapLocation}');
    unawaited(
      _enqueue(
        () => _ref
            .read(gameMapRepositoryProvider)
            .enqueueLocation(MapWsRequests.httpEnqueueBody(wsPayload)),
      ),
    );
  }

  /// `activity.finished` — NPC challenge trigger after a conversation or
  /// capture. The HTTP path covers a backgrounded app whose socket is closed.
  void sendActivityFinished(Map<String, dynamic> wsPayload) {
    if (_sentOverSocket(wsPayload)) {
      return;
    }
    _log.info('WS not ready — HTTP POST ${ApiEndpoints.gameActivityFinished}');
    unawaited(
      _enqueue(
        () => _ref
            .read(gameMapRepositoryProvider)
            .enqueueActivityFinished(MapWsRequests.httpEnqueueBody(wsPayload)),
      ),
    );
  }

  /// `map.view.keepalive` / `map.view.closed`: socket only (there is no HTTP
  /// route). A lost one is harmless: the view lapses after 120 s and the
  /// next list request registers it again.
  bool sendMapView(Map<String, dynamic> wsPayload) =>
      _sentOverSocket(wsPayload);

  Future<void> _enqueue(Future<void> Function() post) async {
    try {
      await post();
    } catch (e, st) {
      _log.warning('Map HTTP enqueue failed', e, st);
    }
  }
}
