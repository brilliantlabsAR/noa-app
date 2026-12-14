import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/overlay_map_marker_gate.dart';
import 'package:noa/services/app_overlay_manager.dart';

void main() {
  const me = FriendLocation(
    userId: 'me',
    name: 'Me',
    latitude: 0,
    longitude: 0,
  );
  const npc = FriendLocation(
    userId: 'npc',
    name: 'Npc',
    latitude: 1,
    longitude: 1,
    isNpc: true,
  );
  const friend = FriendLocation(
    userId: 'f1',
    name: 'Friend',
    latitude: 2,
    longitude: 2,
  );

  group('OverlayMapMarkerGate.friendsForMarkers', () {
    test('no overlay keeps every marker', () {
      final out = OverlayMapMarkerGate.friendsForMarkers(
        friends: const [me, npc, friend],
        selfUserId: 'me',
        overlayActive: false,
      );
      expect(out.map((f) => f.userId), ['me', 'npc', 'f1']);
    });

    test('overlay keeps self only', () {
      final out = OverlayMapMarkerGate.friendsForMarkers(
        friends: const [me, npc, friend],
        selfUserId: ' me ',
        overlayActive: true,
      );
      expect(out.map((f) => f.userId), ['me']);
    });

    test('overlay with no self in list publishes nothing', () {
      expect(
        OverlayMapMarkerGate.friendsForMarkers(
          friends: const [npc, friend],
          selfUserId: 'me',
          overlayActive: true,
        ),
        isEmpty,
      );
      expect(
        OverlayMapMarkerGate.friendsForMarkers(
          friends: const [me, npc],
          selfUserId: '',
          overlayActive: true,
        ),
        isEmpty,
      );
    });

    test('game overlay hides self too', () {
      expect(
        OverlayMapMarkerGate.friendsForMarkers(
          friends: const [me, npc, friend],
          selfUserId: 'me',
          overlayActive: true,
          hideSelf: true,
        ),
        isEmpty,
      );
    });

    test('hideSelf is ignored without an overlay', () {
      final out = OverlayMapMarkerGate.friendsForMarkers(
        friends: const [me, npc, friend],
        selfUserId: 'me',
        overlayActive: false,
        hideSelf: true,
      );
      expect(out.map((f) => f.userId), ['me', 'npc', 'f1']);
    });
  });

  group('OverlayMapMarkerGate.hideSelfFor', () {
    test('encounter and NPC talk hide self', () {
      expect(
        OverlayMapMarkerGate.hideSelfFor(ActiveOverlayKind.encounter),
        isTrue,
      );
      expect(
        OverlayMapMarkerGate.hideSelfFor(ActiveOverlayKind.npcTalk),
        isTrue,
      );
      // Noa speaking (no picture): the player's avatar stays.
      expect(
        OverlayMapMarkerGate.hideSelfFor(
          ActiveOverlayKind.npcTalk,
          talkHasPortrait: false,
        ),
        isFalse,
      );
      for (final kind in [
        ActiveOverlayKind.none,
        ActiveOverlayKind.genesis,
        ActiveOverlayKind.evolution,
        ActiveOverlayKind.program,
      ]) {
        expect(OverlayMapMarkerGate.hideSelfFor(kind), isFalse);
      }
    });
  });
}
