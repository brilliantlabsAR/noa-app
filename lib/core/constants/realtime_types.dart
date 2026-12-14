import 'package:noa/core/constants/fcm_types.dart';

/// Common JSON keys on WebSocket envelopes.
abstract final class RealtimePayloadKeys {
  static const type = 'type';
  static const event = 'event';
  static const userId = 'userId';
  static const category = 'category';
  static const data = 'data';
  static const clientRequestId = 'clientRequestId';
  static const map = 'map';
  static const location = 'location';
  static const viewport = 'viewport';
  static const query = 'query';
}

/// WebSocket control-plane messages (not routed to [AppMessageRouter]).
abstract final class RealtimeControlTypes {
  static const connectionReady = 'connection.ready';
  static const ping = 'ping';
  static const pong = 'pong';

  /// Plain-text heartbeat reply from the server (non-JSON).
  static const plainPong = 'pong!';

  /// Protocol-level WS errors only. Async job failures use the same wire
  /// `type` with `category: game|genesis` and are routed as app messages —
  /// see [isRoutableAsyncJobErrorEnvelope].
  /// Protocol-level WS errors only. Async job failures use the same wire
  /// `type` with `category: game|genesis` and are routed as app messages —
  /// see [isRoutableAsyncJobErrorEnvelope].
  static const error = 'error';
  static const unsupportedMessageType = 'unsupported_message_type';
  static const invalidJson = 'invalid_json';

  static const Set<String> all = {
    connectionReady,
    ping,
    pong,
    error,
    unsupportedMessageType,
    invalidJson,
  };
}

/// Client → server WebSocket request types.
abstract final class RealtimeClientTypes {
  /// Dual-write walk location (omit user_id; JWT identity).
  /// WS primary; HTTP `POST /api/game/map/location/` when socket is down.
  static const updateUserLocation = 'update.user.location';

  /// Request global viewport users or local nearby + NPC placements.
  /// WS primary; HTTP `POST /api/game/map/users/` when socket is down.
  static const updateUsersList = 'update.users.list';

  /// A Noa conversation or capture ended — the server may send the nearest
  /// NPC's challenge push ~1 min later. WS primary; HTTP
  /// `POST /api/game/activity/finished/` when socket is down.
  static const activityFinished = 'activity.finished';

  /// The map is still open: renews the view the last `update.users.list`
  /// registered (the server keeps it 120 s; it never creates one). WS only.
  static const mapViewKeepalive = 'map.view.keepalive';

  /// The map left the screen: live map and post updates stop. WS only.
  static const mapViewClosed = 'map.view.closed';

  /// Game query fallbacks (HTTP `/api/game/*` is primary).
  static const usersSearch = 'users.search';
  static const userMeGet = 'user.me.get';
}

/// Immediate server → client WebSocket replies (enqueue acks, not app-message).
abstract final class RealtimeAckTypes {
  static const miniappRequestCreated = 'miniapp.request.created';
  static const miniappRequestFailed = 'miniapp.request.failed';
  static const programNodeExecutionQueued = 'program.node.execution.queued';
  static const programNodeExecutionFailed = 'program.node.execution.failed';

  /// Map / game enqueue ack — log only, do not route to features.
  static const gameEventQueued = 'game.event.queued';
  static const gameEventFailed = 'game.event.failed';
  static const userMapError = 'user_map.error';

  static const Set<String> all = {
    miniappRequestCreated,
    miniappRequestFailed,
    programNodeExecutionQueued,
    programNodeExecutionFailed,
    gameEventQueued,
    gameEventFailed,
    userMapError,
  };
}

/// App-message `type` strings delivered over WebSocket ([category] varies).
///
/// Normalized snake_case values match [InboxFcmTypes] / game types where shared.
abstract final class RealtimeAppMessageTypes {
  /// Backend wire format (camelCase).
  static const miniappJobCamel = 'miniappJob';

  /// Normalized Flutter constant — same as [InboxFcmTypes.miniappJob].
  static const miniappJob = InboxFcmTypes.miniappJob;

  /// Backend wire format (camelCase).
  static const programNodeExecutionCamel = 'programNodeExecution';

  static const programNodeExecution = 'program_node_execution';

  /// Global map batched users for a viewport list request.
  static const globalMapUsers = 'global_map_users';

  /// Backend wire format (camelCase) for [globalMapUsers].
  static const globalMapUsersCamel = 'globalMapUsers';

  /// Local map nearby users + NPC placements.
  static const npcDataAndNearbyUsersData = 'npc_data_and_nearby_users_data';

  /// Server nudge: users on one map rung changed (moved, friended, blocked).
  /// `data.map` is `local` or `global`; optional `users` rows and
  /// `removed_ids` let the app patch only those pins.
  static const mapUsersChanged = 'map.users.changed';

  /// Inbound mini-app webhook forwarded over the authenticated WebSocket.
  static const miniappWebhookReceived = 'miniapp.webhook.received';

  /// Today's total usage, same body as `GET /api/users/me/quota/`. Sent
  /// ~3 s after connect (at most once per 30 s) and after a charge.
  static const quotaUpdated = 'quota.updated';
}

/// Types that may complete a pending [GameRealtimeQueryService] waiter.
const Set<String> realtimeGameQueryResultTypes = {
  RealtimeClientTypes.usersSearch,
  RealtimeClientTypes.userMeGet,
  'users.search.result',
  'user.me',
  'user.me.result',
};

/// All WebSocket `type` values that must not enter [AppMessageRouter].
const Set<String> realtimeNonRouterTypes = {
  ...RealtimeControlTypes.all,
  ...RealtimeAckTypes.all,
};

/// Map mode strings for outbound WS location / list payloads.
abstract final class RealtimeMapModes {
  static const global = 'global';
  static const local = 'local';
}
