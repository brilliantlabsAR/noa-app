import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';

final _log = Logger('GameOpenStateSync');

/// Recovery read (`GET /api/game/open/`) on login, socket reconnect and app
/// resume: events sent while the app was away are gone (friend events are
/// socket-only), so what is open comes from the server, fresh.
///
/// - `pvp.challenges`: every live match and unseen result → the PvP relation
///   per opponent; an opponent we held a relation for that is not listed has
///   nothing open (`none`).
/// - `friend_requests`: pending both ways → pending received / sent; a
///   pending status we held for someone not listed is dropped, so the
///   server's row decides.
/// - `npc`: the map pins carry the same state (the map reloads them on the
///   same triggers) and a lost session reopens from the `encounter_active`
///   refusal — logged only.
///
/// `game_available: false` leaves `npc` / `pvp` out: keep what we have.
/// Game features off (profile `gameMode`): NPC invites and PvP are not
/// applied; turning them back on reads again at once.
///
/// Initialize once in [NavigationShell] via `ref.read(gameOpenStateSyncProvider)`.
final gameOpenStateSyncProvider = Provider<void>((ref) {
  ref.keepAlive();
  Timer? debounce;
  var generation = 0;

  void schedule(String reason) {
    debounce?.cancel();
    // Login, resume and reconnect often fire together — one read.
    debounce = Timer(const Duration(milliseconds: 800), () {
      final run = ++generation;
      unawaited(
        _sync(
          ref,
          reason,
          isCurrent: () => run == generation,
          retry: () => schedule('retry'),
        ),
      );
    });
  }

  // `container.listen`: the realtime service reads the message router, which
  // reaches providers this one writes — a graph edge back is a
  // CircularDependencyError (see story_notifier).
  final socketSub = ref.container.listen<bool>(
    realtimeConnectionServiceProvider.select((s) => s.isConnected),
    (previous, connected) {
      if (connected && previous != true) {
        schedule('reconnect');
      }
    },
  );
  final foregroundSub = ref.container.listen<bool>(
    appStateManagerProvider.select((s) => s.isForeground),
    (previous, foreground) {
      if (foreground && previous == false) {
        schedule('resume');
      }
    },
  );
  final userSub = ref.container.listen<String?>(
    appStateManagerProvider.select((s) => s.isLoggedIn ? s.userId : null),
    (previous, userId) {
      if (userId != null && userId.isNotEmpty && userId != previous) {
        schedule('login');
      }
    },
  );
  final gameSub = ref.container.listen<bool>(
    appStateManagerProvider.select((s) => s.gameMode),
    (previous, gameOn) {
      if (gameOn && previous == false) {
        schedule('game_on');
      }
    },
  );
  ref.onDispose(() {
    debounce?.cancel();
    generation++;
    socketSub.close();
    foregroundSub.close();
    userSub.close();
    gameSub.close();
  });

  final userId = userSub.read();
  if (userId != null && userId.isNotEmpty) {
    schedule('start');
  }
});

Future<void> _sync(
  Ref ref,
  String reason, {
  required bool Function() isCurrent,
  required void Function() retry,
}) async {
  final gameOn = ref.read(appStateManagerProvider).gameMode;
  // A retry only re-reads open state; invites and blocks were just loaded.
  if (reason != 'retry') {
    // Unread NPC invites light the map (!) and open the Y/N prompt; the
    // inbox list is session-local, so reload them on the same triggers.
    if (gameOn) {
      unawaited(_restoreInvites(ref));
    }
    // Blocked users are filtered out of the map and search.
    unawaited(ref.read(safetyProvider.notifier).refreshBlocked());
  }
  final startedAt = DateTime.now();
  Map<String, dynamic> body;
  try {
    body = await ref.read(gameRepositoryProvider).getOpenState();
  } catch (e) {
    _log.warning('open state read failed ($reason): $e');
    return;
  }
  if (!ref.mounted || !isCurrent()) {
    return;
  }
  // A live event that landed while the read was in flight is newer than
  // the answer: keep it and let the next trigger re-sync.
  final requests = body['friend_requests'];
  if (requests is Map) {
    if (FriendRelationshipApplier.lastLiveWriteAt.isAfter(startedAt)) {
      // Re-read soon (debounced) so a request answered server-side while
      // away does not stay pending until the next login.
      _log.info('[OPEN_STATE] friend event during read — skip requests');
      retry();
    } else {
      applyOpenFriendRequests(
        ref,
        requests.cast<String, dynamic>(),
        readStartedAt: startedAt,
      );
    }
  }
  final gameAvailable = body['game_available'] == true;
  if (gameAvailable && gameOn) {
    final pvp = body['pvp'];
    if (pvp is Map) {
      if (pvpRelationsLastLiveWriteAt.isAfter(startedAt)) {
        _log.info('[OPEN_STATE] PvP event during read — skip pvp');
        retry();
      } else {
        applyOpenPvp(ref, pvp.cast<String, dynamic>());
      }
    }
  }
  final npc = body['npc'];
  final npcMap = npc is Map ? npc : const {};
  final active = npcMap['active_session'];
  final open = npcMap['open_challenges'];
  _log.info(
    '[OPEN_STATE] $reason game=$gameAvailable '
    'npc_session=${active is Map ? active['session_id'] : '-'} '
    'npc_open=${open is List ? open.length : 0} '
    'pvp=${body['pvp'] is Map ? ((body['pvp'] as Map)['challenges'] as List?)?.length ?? 0 : '-'}',
  );
}

Future<void> _restoreInvites(Ref ref) async {
  try {
    await ref.read(notificationsListProvider.notifier).restoreGameInvites();
  } catch (e) {
    _log.fine('invite reload failed: $e');
  }
}

/// `pvp.challenges` is every live match and unseen result for the viewer.
void applyOpenPvp(Ref ref, Map<String, dynamic> pvp) {
  final list = pvp['challenges'];
  if (list is! List) {
    return;
  }
  final controller = ref.read(pvpRelationsProvider.notifier);
  final blocked = ref.read(safetyProvider).blockedUserIds;
  final next = <String, PvpRelation>{};
  final opponents = <String, FriendSearchUser>{};
  for (final row in list) {
    if (row is! Map) {
      continue;
    }
    var relation = PvpRelation.fromPvpObject(row.cast<String, dynamic>());
    // Blocked either way: the server may still list the match.
    if (relation == null || blocked.contains(relation.opponentId)) {
      continue;
    }
    final opponent = pvpOpponentFromRow(row.cast<String, dynamic>());
    if (opponent != null) {
      opponents[opponent.userId] = opponent;
    }
    // Opened on this phone while its seen POST is in flight: the server
    // still lists it unseen; the badge must not come back.
    if (relation.state == PvpRelationState.resultUnseen &&
        // container.read: the encounter graph reaches providers this sync
        // writes (see the listeners above).
        ref.container
            .read(encounterControllerProvider.notifier)
            .isPvpResultSeenMarked(relation.challengeId)) {
      relation = relation.copyWith(state: PvpRelationState.none);
    }
    // One relation per opponent: a rematch can be live while the last
    // match's result is still unseen, and the list may name both. The live
    // match wins, whatever the order.
    final existing = next[relation.opponentId];
    if (existing != null && _isLiveMatch(existing) && !_isLiveMatch(relation)) {
      continue;
    }
    next[relation.opponentId] = relation;
  }
  for (final opponentId in controller.state.keys) {
    next.putIfAbsent(
      opponentId,
      () => PvpRelation(opponentId: opponentId, state: PvpRelationState.none),
    );
  }
  controller.state = next;
  ref.read(pvpOpponentProfilesProvider.notifier).state = opponents;
}

bool _isLiveMatch(PvpRelation r) =>
    r.state != PvpRelationState.none &&
    r.state != PvpRelationState.resultUnseen;

/// `friend_requests.received` / `.sent`: `{requestId, userId, name, avatar…}`.
void applyOpenFriendRequests(
  Ref ref,
  Map<String, dynamic> requests, {
  DateTime? readStartedAt,
}) {
  final pendingIds = <String>{};
  void applyAll(Object? raw, FriendRequestStatus status) {
    if (raw is! List) {
      return;
    }
    for (final item in raw) {
      if (item is! Map) {
        continue;
      }
      final userId = item['userId']?.toString().trim() ?? '';
      if (userId.isEmpty) {
        continue;
      }
      pendingIds.add(userId);
      final requestId = item['requestId']?.toString().trim() ?? '';
      FriendRelationshipApplier.apply(
        ref,
        userId: userId,
        status: status,
        displayName: item['name']?.toString(),
        friendRequestId: requestId.isEmpty ? null : requestId,
        avatar: item['avatar']?.toString(),
        readStartedAt: readStartedAt,
      );
    }
  }

  applyAll(requests['received'], FriendRequestStatus.pendingReceived);
  applyAll(requests['sent'], FriendRequestStatus.pendingSent);

  // A pending status held for someone the server no longer lists (answered,
  // cancelled or expired while away): drop it so their row decides.
  final overrides = ref.read(friendRelationshipOverridesProvider.notifier);
  final stale = [
    for (final e in overrides.state.entries)
      if (!pendingIds.contains(e.key) &&
          (e.value == FriendRequestStatus.pendingReceived ||
              e.value == FriendRequestStatus.pendingSent))
        e.key,
  ];
  if (stale.isNotEmpty) {
    overrides.state = {...overrides.state}
      ..removeWhere((id, _) => stale.contains(id));
  }
}
