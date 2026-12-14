import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/mappers/friend_api_mapper.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/core/api/rate_limit.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';

final _log = Logger('GameRealtimeQuery');

/// Pending game query waits keyed by `clientRequestId`.
final gameRealtimeQueryServiceProvider = Provider<GameRealtimeQueryService>((
  ref,
) {
  final service = GameRealtimeQueryService(ref);
  ref.onDispose(service.cancelAll);
  return service;
});

class GameRealtimeQueryService {
  GameRealtimeQueryService(this._ref);

  final Ref _ref;
  final Map<String, Completer<Map<String, dynamic>>> _pending = {};
  final _rng = Random();

  static const Duration defaultTimeout = Duration(seconds: 20);

  String _newRequestId() =>
      'gq_${DateTime.now().microsecondsSinceEpoch}_${_rng.nextInt(1 << 32)}';

  Map<String, dynamic> _envelope({
    required String event,
    required String clientRequestId,
    Map<String, dynamic>? extra,
  }) {
    return {
      RealtimePayloadKeys.type: event,
      RealtimePayloadKeys.event: event,
      RealtimePayloadKeys.clientRequestId: clientRequestId,
      ...?extra,
    };
  }

  Future<Map<String, dynamic>> _request({
    required String event,
    Map<String, dynamic>? extra,
    Duration timeout = defaultTimeout,
  }) async {
    final clientRequestId = _newRequestId();
    final completer = Completer<Map<String, dynamic>>();
    _pending[clientRequestId] = completer;

    final payload = _envelope(
      event: event,
      clientRequestId: clientRequestId,
      extra: extra,
    );
    _ref.read(realtimeConnectionServiceProvider.notifier).sendJson(payload);
    _log.fine('Sent $event id=$clientRequestId');

    try {
      return await completer.future.timeout(
        timeout,
        onTimeout: () {
          _pending.remove(clientRequestId);
          throw TimeoutException(
            'Timed out waiting for $event ($clientRequestId)',
          );
        },
      );
    } catch (_) {
      _pending.remove(clientRequestId);
      rethrow;
    }
  }

  /// Completes a pending waiter when [message] carries a matching request id.
  bool tryDeliver(AppMessage message) {
    return tryDeliverRaw(type: message.type, flat: message.flat);
  }

  /// Used for non-router acks (`game.event.failed`) from the socket layer.
  bool tryDeliverRaw({
    required String? type,
    required Map<String, dynamic> flat,
  }) {
    final requestId =
        (flat[RealtimePayloadKeys.clientRequestId] ?? flat['client_request_id'])
            ?.toString()
            .trim() ??
        '';
    if (requestId.isEmpty) {
      return false;
    }

    final completer = _pending[requestId];
    if (completer == null || completer.isCompleted) {
      return false;
    }

    final resolvedType = (type ?? '').trim();
    if (resolvedType == RealtimeAckTypes.gameEventQueued) {
      // Still waiting for the result payload.
      return false;
    }

    if (resolvedType == RealtimeAckTypes.gameEventFailed &&
        flat['code']?.toString() == 'rate_limited') {
      _pending.remove(requestId);
      completer.completeError(
        RateLimitedException(retryAfter: retryAfterFrom(flat)),
      );
      return true;
    }

    if (resolvedType == RealtimeAckTypes.gameEventFailed ||
        resolvedType == RealtimeAckTypes.userMapError) {
      _pending.remove(requestId);
      completer.completeError(
        StateError(
          'Game realtime query failed type=$resolvedType id=$requestId',
        ),
      );
      return true;
    }

    // Accept known result types, or request-echo names.
    if (!realtimeGameQueryResultTypes.contains(resolvedType) &&
        !resolvedType.startsWith('users.') &&
        !resolvedType.startsWith('user.me')) {
      return false;
    }

    _pending.remove(requestId);
    completer.complete(Map<String, dynamic>.from(flat));
    return true;
  }

  void cancelAll() {
    for (final entry in _pending.entries) {
      if (!entry.value.isCompleted) {
        entry.value.completeError(StateError('Game realtime query cancelled'));
      }
    }
    _pending.clear();
  }

  Future<List<FriendSearchUser>> searchUsers(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      return const [];
    }
    final flat = await _request(
      event: RealtimeClientTypes.usersSearch,
      extra: {RealtimePayloadKeys.query: trimmed},
    );
    return parseUserSearchPage(_payloadData(flat)).users;
  }

  Future<UserProfileDetail> fetchUserMe({UserProfileDetail? mergeWith}) async {
    final flat = await _request(event: RealtimeClientTypes.userMeGet);
    final data = _payloadData(flat);
    if (data is Map<String, dynamic>) {
      return userProfileDetailFromApiJson(data, mergeWith: mergeWith);
    }
    if (data is Map) {
      return userProfileDetailFromApiJson(
        data.cast<String, dynamic>(),
        mergeWith: mergeWith,
      );
    }
    return userProfileDetailFromApiJson(flat, mergeWith: mergeWith);
  }

  /// Prefer nested `data` / `result` / `payload` when present.
  dynamic _payloadData(Map<String, dynamic> flat) {
    final nested =
        flat['data'] ?? flat['result'] ?? flat['payload'] ?? flat['users'];
    if (nested is Map || nested is List) {
      return nested;
    }
    return flat;
  }
}
