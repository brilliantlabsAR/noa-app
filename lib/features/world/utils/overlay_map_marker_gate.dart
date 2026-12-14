import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/services/app_overlay_manager.dart';

/// Map clutter while an interactive overlay (encounter / genesis / evolution /
/// program) owns the screen: publish self only, restore the full set on exit.
/// Game encounters (PvP / PvE / challenge) hide self too — the overlay draws
/// both avatars itself — and so does an NPC talking (its portrait is the
/// avatar). Genesis / evolution / program keep self.
abstract final class OverlayMapMarkerGate {
  OverlayMapMarkerGate._();

  /// Native marker input: self-only while [overlayActive], unchanged otherwise.
  static List<FriendLocation> friendsForMarkers({
    required List<FriendLocation> friends,
    required String selfUserId,
    required bool overlayActive,
    bool hideSelf = false,
  }) {
    if (!overlayActive) {
      return friends;
    }
    final sid = selfUserId.trim();
    if (sid.isEmpty || hideSelf) {
      return const <FriendLocation>[];
    }
    return friends.where((f) => f.userId == sid).toList(growable: false);
  }

  /// Self avatar is hidden for game encounters (PvP / PvE / challenge) and
  /// for an NPC talking (its portrait takes the avatar slot).
  /// [talkHasPortrait] false (Noa speaking, no picture): the slot is
  /// empty, so the player's own avatar stays on the map.
  static bool hideSelfFor(
    ActiveOverlayKind kind, {
    bool talkHasPortrait = true,
  }) {
    return kind == ActiveOverlayKind.encounter ||
        (kind == ActiveOverlayKind.npcTalk && talkHasPortrait);
  }
}
