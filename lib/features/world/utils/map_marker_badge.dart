import 'package:noa/core/constants/location_constants.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/models/friend_search_user.dart';

/// Whether a map pin should show the `!` nudge.
///
/// Source of truth is session [challengeCount] (and a pending PvP id until the
/// next placement). Inbox unread / [FriendLocation.notificationCount] must not
/// drive this. Incoming friend requests use [relationship], not inbox count.
bool mapMarkerHasNudge({
  required int challengeCount,
  String? pendingChallengeId,
  FriendRequestStatus relationship = FriendRequestStatus.none,
}) {
  if (challengeCount > 0) {
    return true;
  }
  final pendingId = pendingChallengeId?.trim() ?? '';
  if (pendingId.isNotEmpty) {
    return true;
  }
  return relationship == FriendRequestStatus.pendingReceived;
}

/// A Local NPC the player can start right now: within
/// [LocationConstants.npcEncounterReachMeters] of the viewer (the same gate
/// the tap pre-check and the server use). Its `!` lights up so "in range"
/// is visible before a tap. No viewer fix → false.
/// Never for the player's own NPCs ([ownNpcIds]): the server refuses an
/// encounter with an NPC you created (`own_npc`).
bool npcInReach({
  required FriendLocation npc,
  required double? viewerLat,
  required double? viewerLng,
  Set<String> ownNpcIds = const {},
}) {
  if (!npc.isNpc || viewerLat == null || viewerLng == null) {
    return false;
  }
  if (ownNpcIds.contains(npc.userId)) {
    return false;
  }
  final meters = WorldMarkerMetrics.metersBetween(
    viewerLat: viewerLat,
    viewerLng: viewerLng,
    peerLat: npc.latitude,
    peerLng: npc.longitude,
  );
  return meters <= LocationConstants.npcEncounterReachMeters;
}

/// Ids of the NPCs in [friends] within reach — part of the marker sync key,
/// so walking across the boundary repaints the sprite instead of only
/// resizing it.
Set<String> npcIdsInReach(
  List<FriendLocation> friends, {
  required double? viewerLat,
  required double? viewerLng,
  Set<String> ownNpcIds = const {},
}) {
  if (viewerLat == null || viewerLng == null) {
    return const {};
  }
  return {
    for (final f in friends)
      if (npcInReach(
        npc: f,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        ownNpcIds: ownNpcIds,
      ))
        f.userId,
  };
}
