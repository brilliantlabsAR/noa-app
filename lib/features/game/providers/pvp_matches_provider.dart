import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/services/pvp_challenge_entry.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('PvpMatches');

/// One live PvP match (with a friend, or a non-friend named by open state).
@immutable
class PvpMatch {
  const PvpMatch({required this.relation, required this.opponent});

  final PvpRelation relation;
  final FriendSearchUser opponent;

  String get name => opponent.displayName;

  bool get needsPlayer => relation.isActionable;
}

/// Friends the player can challenge: the friends list without NPCs.
final pvpFriendsProvider = Provider<AsyncValue<List<FriendSearchUser>>>((ref) {
  return ref
      .watch(friendsListProvider)
      .whenData(
        (friends) => [
          for (final f in friends)
            if (!f.isNpc) f,
        ],
      );
});

/// Live matches, the ones waiting on the player first.
///
/// Open state ([pvpRelationsProvider], read on login / reconnect / resume)
/// gives every live match, so matches show right after a restart; a friend
/// row's own `pvp` is only a fallback. A match with someone who is not a friend comes from open state, which
/// names the opponent ([pvpOpponentProfilesProvider]); blocked users never
/// show. Game features off: none (no list, dot or callout for them).
final pvpMatchesProvider = Provider<List<PvpMatch>>((ref) {
  if (!ref.watch(appStateManagerProvider.select((s) => s.gameMode))) {
    return const [];
  }
  final friends = ref.watch(pvpFriendsProvider).value ?? const [];
  final live = ref.watch(pvpRelationsProvider);
  final matches = <PvpMatch>[];
  for (final friend in friends) {
    final relation = live[friend.userId] ?? friend.pvpRelation;
    if (relation == null || relation.state == PvpRelationState.none) {
      continue;
    }
    matches.add(PvpMatch(relation: relation, opponent: friend));
  }
  final friendIds = {for (final f in friends) f.userId};
  final others = ref.watch(pvpOpponentProfilesProvider);
  final blocked = ref.watch(safetyProvider.select((s) => s.blockedUserIds));
  for (final entry in live.entries) {
    final relation = entry.value;
    final opponent = others[entry.key];
    if (opponent == null ||
        friendIds.contains(entry.key) ||
        blocked.contains(entry.key) ||
        relation.state == PvpRelationState.none) {
      continue;
    }
    matches.add(PvpMatch(relation: relation, opponent: opponent));
  }
  matches.sort((a, b) {
    if (a.needsPlayer != b.needsPlayer) {
      return a.needsPlayer ? -1 : 1;
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return matches;
});

/// The match with [opponentId], if one is live.
PvpMatch? pvpMatchWith(List<PvpMatch> matches, String opponentId) {
  for (final m in matches) {
    if (m.opponent.userId == opponentId) {
      return m;
    }
  }
  return null;
}

/// Opens a match: the turn or the incoming challenge. A match that only
/// waits on the opponent says so instead.
Future<void> openPvpMatch(WidgetRef ref, PvpMatch match) async {
  if (!match.relation.isActionable) {
    LocalNotification.showInfo("Waiting for ${match.name}'s move.");
    return;
  }
  _log.info(
    '[PVP_MATCH] open ${match.opponent.userId} '
    'state=${match.relation.state.name}',
  );
  final opened = await openPvpFromRelation(
    ref,
    relation: match.relation,
    friendUserId: match.opponent.userId,
    friendName: match.name,
    friendAvatarUrl: match.opponent.avatar,
  );
  if (!opened) {
    LocalNotification.showInfo('Nothing to play with ${match.name} right now.');
  }
}
