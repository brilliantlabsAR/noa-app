import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';

/// Tap rules for map markers (Global users, Local users, Local NPCs).
abstract final class WorldMarkerTapPolicy {
  WorldMarkerTapPolicy._();

  /// NPC with a session challenge / pending invite (not inbox unread).
  static bool hasNpcNudge(FriendLocation friend) {
    if (!friend.isNpc) {
      return false;
    }
    if (mapMarkerHasNudge(
      challengeCount: friend.challengeCount,
      pendingChallengeId: friend.pendingChallengeId,
    )) {
      return true;
    }
    final text = friend.lastChallengeText?.trim();
    if (text != null && text.isNotEmpty) {
      return true;
    }
    return false;
  }

  static bool canTap(FriendLocation friend, MapZoomLevel level) {
    if (friend.isNpc) {
      return level == MapZoomLevel.local;
    }
    return true;
  }

  /// Local NPC — every first tap goes to the NPC flow: an invite opens Y/N,
  /// no invite starts when in reach, otherwise "Walk N m closer" shows under
  /// its name. The `!` only marks a live invite, so it no longer gates taps.
  static bool npcStartsEncounterOnFirstTap(
    FriendLocation friend,
    MapZoomLevel level,
  ) {
    return friend.isNpc && (level == MapZoomLevel.local);
  }

  /// Legacy alias — prefer [npcStartsEncounterOnFirstTap].
  static bool npcOpensProfileOnFirstTap(
    FriendLocation friend,
    MapZoomLevel level,
  ) {
    return npcStartsEncounterOnFirstTap(friend, level);
  }

  static bool npcDeselectOnSecondTap(
    FriendLocation friend,
    MapZoomLevel level,
  ) {
    return friend.isNpc && (level == MapZoomLevel.local);
  }
}
