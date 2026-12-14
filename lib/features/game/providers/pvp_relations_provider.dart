import 'package:flutter_riverpod/legacy.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';

/// opponent userId → what the viewer can do in PvP with them right now.
///
/// Written from PvP events (turn fields), GET challenge state and local match
/// transitions. Read by the map nudge and the friend profile action so both
/// follow whose turn it is — the gateway's map count still lights both
/// players while a match is live.
final pvpRelationsProvider = StateProvider<Map<String, PvpRelation>>((ref) {
  ref.keepAlive();
  return const {};
});

/// opponent userId → who they are, from `/api/game/open/` PvP rows
/// (`opponent_name`, `opponent_avatar*`). Lets the Friends tab list a match
/// with someone who is not a friend (the friends board has no row for them).
/// Replaced on every open-state read.
final pvpOpponentProfilesProvider =
    StateProvider<Map<String, FriendSearchUser>>((ref) {
      ref.keepAlive();
      return const {};
    });

/// The opponent named by an open-state PvP row, or null when it names none.
FriendSearchUser? pvpOpponentFromRow(Map<String, dynamic> row) {
  final id = row['opponent_id']?.toString().trim() ?? '';
  final name = row['opponent_name']?.toString().trim() ?? '';
  if (id.isEmpty || name.isEmpty) {
    return null;
  }
  final avatarId = row['opponent_avatar_id']?.toString().trim();
  final version = row['opponent_avatar_version'];
  return FriendSearchUser(
    userId: id,
    username: '',
    name: name,
    avatar: row['opponent_avatar']?.toString(),
    // Cache key: the avatar URL rotates, id + version do not.
    avatarId: (avatarId == null || avatarId.isEmpty) ? null : avatarId,
    avatarVersion: version is num
        ? version.toInt()
        : int.tryParse(version?.toString() ?? ''),
  );
}

/// When a live event last wrote a relation; the recovery read must not
/// overwrite anything newer than the moment it started.
DateTime pvpRelationsLastLiveWriteAt = DateTime.fromMillisecondsSinceEpoch(0);

/// Upsert one opponent's relation. [PvpRelationState.none] is kept (not
/// removed) so a stale "match live" count from the gateway stays suppressed.
///
/// [readStartedAt] marks a server read (stats, GET challenge): it is dropped
/// when a live write landed after the read started, and it does not count as
/// a live write itself. An identical relation is not rewritten (no marker
/// rebuild), and a late turn event cannot reopen a match already ended.
void applyPvpRelation(
  StateController<Map<String, PvpRelation>> controller,
  PvpRelation relation, {
  DateTime? readStartedAt,
}) {
  if (readStartedAt != null &&
      pvpRelationsLastLiveWriteAt.isAfter(readStartedAt)) {
    return;
  }
  final current = controller.state[relation.opponentId];
  if (current == relation ||
      (current != null && _reopensEndedMatch(current, relation))) {
    return;
  }
  if (readStartedAt == null) {
    pvpRelationsLastLiveWriteAt = DateTime.now();
  }
  controller.state = {...controller.state, relation.opponentId: relation};
}

/// An ended match (none / result waiting) going back to a live state for
/// the same challenge only happens when an older event arrives late.
bool _reopensEndedMatch(PvpRelation current, PvpRelation next) {
  final id = current.challengeId;
  if (id == null || id.isEmpty || id != next.challengeId) {
    return false;
  }
  final ended =
      current.state == PvpRelationState.none ||
      current.state == PvpRelationState.resultUnseen;
  final live =
      next.state != PvpRelationState.none &&
      next.state != PvpRelationState.resultUnseen;
  return ended && live;
}
