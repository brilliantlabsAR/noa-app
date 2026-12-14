import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/services/game/game_fcm_payload.dart'
    show
        gameChallengeDescription,
        gameFcmWaitDuration,
        flattenGameFcmData,
        isClientGameFcmType;
import 'package:noa/services/game/game_fcm_routing.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/genesis/genesis_fcm_payload.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'game_async_coordinator.g.dart';

final _log = Logger('GameAsyncCoordinator');

/// FCM game completion signal for a pending [waitFor] call.
///
/// Use [routing] for ids only; fetch authoritative state via GET (or POST+GET).
class GameFcmEvent {
  final String type;
  final GameFcmRouting routing;
  final String? declineText;
  final String? challengeDescription;

  /// Normalized flat FCM payload (snake_case keys) for wizard / decline copy.
  final Map<String, dynamic> flat;

  const GameFcmEvent({
    required this.type,
    required this.routing,
    required this.flat,
    this.declineText,
    this.challengeDescription,
  });

  int? get jobRequestId => routing.jobRequestId;

  String? get sessionId => routing.sessionId;

  String? get challengeId => routing.challengeId;

  String? get profileSlug => routing.profileSlug;

  /// Copy for UI when [type] is [GameFcmTypes.error].
  String get userFacingMessage {
    if (type != GameFcmTypes.error) {
      return InteractionConstants.gameFcmServerErrorMessage;
    }
    final body = pveString(flat, 'body');
    if (body != null && body.isNotEmpty) {
      return body;
    }
    final title = pveString(flat, 'title');
    if (title != null && title.isNotEmpty) {
      return title;
    }
    return InteractionConstants.gameFcmServerErrorMessage;
  }
}

class _PendingWait {
  _PendingWait({
    required this.expectedTypes,
    this.sessionId,
    this.jobRequestId,
    required this.completer,
  });

  final Set<String> expectedTypes;
  final String? sessionId;
  final int? jobRequestId;
  final Completer<GameFcmEvent> completer;

  /// The future [GameAsyncCoordinator.waitFor] handed out (timeout-wrapped
  /// when a timeout is set), so [GameAsyncCoordinator.cancelPendingWait]
  /// finds the wait by either future.
  Future<GameFcmEvent>? returned;

  bool matches(GameFcmEvent event) {
    if (!expectedTypes.contains(event.type)) {
      return false;
    }
    if (sessionId != null &&
        sessionId!.isNotEmpty &&
        event.sessionId != null &&
        event.sessionId != sessionId) {
      return false;
    }
    if (jobRequestId != null &&
        event.jobRequestId != null &&
        event.jobRequestId != jobRequestId) {
      return false;
    }
    return true;
  }
}

class _OrphanedEvent {
  _OrphanedEvent(this.event) : receivedAt = DateTime.now();

  final GameFcmEvent event;
  final DateTime receivedAt;
}

/// Waits for game FCM events after an enqueue HTTP 200.
@Riverpod(keepAlive: true)
class GameAsyncCoordinator extends _$GameAsyncCoordinator {
  final List<_PendingWait> _pending = [];
  final List<_OrphanedEvent> _orphaned = [];

  /// Prevents duplicate foreground delivery of the same FCM from entering the
  /// orphan buffer after a pending [waitFor] already consumed it.
  final Set<String> _deliveredDedupeKeys = {};

  @override
  void build() {}

  String _dedupeKey(GameFcmEvent event) {
    final jobId = event.jobRequestId;
    final inboxId = pveString(event.flat, 'in_app_notification_id');
    final genesisProgress = genesisInteractProgressKey(event.flat);
    return '${event.type}|${event.sessionId ?? ''}|${jobId ?? ''}|'
        '${inboxId ?? ''}|$genesisProgress';
  }

  void _markDelivered(GameFcmEvent event) {
    _deliveredDedupeKeys.add(_dedupeKey(event));
    const maxKeys = 64;
    if (_deliveredDedupeKeys.length > maxKeys) {
      _deliveredDedupeKeys.remove(_deliveredDedupeKeys.first);
    }
  }

  bool _wasAlreadyDelivered(GameFcmEvent event) {
    return _deliveredDedupeKeys.contains(_dedupeKey(event));
  }

  void _pruneOrphaned() {
    final cutoff = DateTime.now().subtract(gameFcmWaitDuration);
    _orphaned.removeWhere((o) => o.receivedAt.isBefore(cutoff));
    const maxOrphans = 16;
    if (_orphaned.length > maxOrphans) {
      _orphaned.removeRange(0, _orphaned.length - maxOrphans);
    }
  }

  GameFcmEvent? _consumeOrphaned(_PendingWait wait) {
    for (var i = _orphaned.length - 1; i >= 0; i--) {
      final orphan = _orphaned[i].event;
      if (!wait.matches(orphan) || _wasAlreadyDelivered(orphan)) {
        continue;
      }
      _orphaned.removeAt(i);
      _markDelivered(orphan);
      return orphan;
    }
    return null;
  }

  /// Cancels a single pending [waitFor] future (e.g. when enqueue fails).
  void cancelPendingWait(Future<GameFcmEvent> future) {
    for (final wait in List<_PendingWait>.from(_pending)) {
      if (identical(wait.completer.future, future) ||
          identical(wait.returned, future)) {
        _pending.remove(wait);
        // Nobody awaits a cancelled wait — keep its error unobserved-safe.
        future.ignore();
        if (!wait.completer.isCompleted) {
          wait.completer.completeError(StateError('Game wait cancelled'));
        }
        return;
      }
    }
  }

  /// Registers a wait; prefer starting this before the enqueue HTTP call so a
  /// fast FCM is not dropped when the POST is still in flight.
  ///
  /// When [timeout] is null, waits until FCM arrives or [cancelAll] runs.
  Future<GameFcmEvent> waitFor({
    required Set<String> expectedTypes,
    String? sessionId,
    int? jobRequestId,
    Duration? timeout = gameFcmWaitDuration,
  }) {
    final completer = Completer<GameFcmEvent>();
    final wait = _PendingWait(
      expectedTypes: expectedTypes,
      sessionId: sessionId,
      jobRequestId: jobRequestId,
      completer: completer,
    );
    _pending.add(wait);

    final orphaned = _consumeOrphaned(wait);
    if (orphaned != null) {
      _pending.remove(wait);
      if (!completer.isCompleted) {
        completer.complete(orphaned);
      }
      _log.fine(
        '[FCM] Matched orphaned event type=${orphaned.type} '
        'session_id=${orphaned.sessionId}',
      );
    }

    final future = completer.future;
    if (timeout == null) {
      wait.returned = future;
      return future;
    }

    return wait.returned = future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(wait);
        throw TimeoutException(
          'Timed out waiting for FCM: ${expectedTypes.join(", ")}',
        );
      },
    );
  }

  /// Called when a game/genesis-category message arrives (FCM or WebSocket).
  ///
  /// Returns true when a pending [waitFor] was completed (caller should not
  /// duplicate PvC bootstrap for the same event).
  bool deliverFromEvent(Map<String, dynamic> raw) {
    final normalized = AppMessageParser.normalizeRawPayload(raw);
    final type = normalized['type'] as String?;
    if (type == null ||
        (!isClientGameFcmType(type) && !isGenesisClientFcmType(type))) {
      return false;
    }

    final envelope = Map<String, dynamic>.from(raw);
    envelope.addAll(normalized);
    final flat = flattenGameFcmData(envelope);
    final routing = GameFcmRouting.fromRaw(envelope);
    final event = GameFcmEvent(
      type: type,
      routing: routing,
      flat: flat,
      declineText:
          pveString(flat, 'decline_text') ??
          pvpString(flat, 'decline_narrative'),
      challengeDescription: gameChallengeDescription(flat),
    );
    _log.info(
      '[FCM] Game coordinator: type=$type '
      'profile_slug=${routing.profileSlug} '
      'session_id=${routing.sessionId} '
      'challenge_id=${routing.challengeId} '
      'job_request_id=${routing.jobRequestId}',
    );

    if (_wasAlreadyDelivered(event)) {
      _log.fine(
        '[FCM] Ignoring duplicate delivery type=$type '
        'job_request_id=${routing.jobRequestId}',
      );
      return false;
    }

    var delivered = false;
    for (final wait in List<_PendingWait>.from(_pending)) {
      if (wait.matches(event)) {
        _pending.remove(wait);
        if (!wait.completer.isCompleted) {
          wait.completer.complete(event);
        }
        _markDelivered(event);
        delivered = true;
      }
    }
    if (!delivered) {
      _orphaned.add(_OrphanedEvent(event));
      _pruneOrphaned();
      _log.fine(
        '[FCM] Buffered orphan type=$type session_id=${routing.sessionId}',
      );
    }
    return delivered;
  }

  /// Drops buffered orphans of [type] once they were handled elsewhere, so a
  /// stale one cannot complete a later wait (e.g. a late
  /// `challenge_turn_conflict` matching the player's next valid submit).
  void discardOrphaned(String type) {
    _orphaned.removeWhere((o) => o.event.type == type);
  }

  /// Alias for [deliverFromEvent] — FCM and WebSocket share the same path.
  bool deliverFromFcm(Map<String, dynamic> raw) => deliverFromEvent(raw);

  void cancelAll() {
    for (final wait in _pending) {
      if (!wait.completer.isCompleted) {
        wait.completer.completeError(StateError('Game wait cancelled'));
      }
    }
    _pending.clear();
    _orphaned.clear();
    _deliveredDedupeKeys.clear();
  }
}
