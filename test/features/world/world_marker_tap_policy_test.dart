import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/world_marker_tap_policy.dart';

void main() {
  FriendLocation user({bool npc = false, int badge = 0}) {
    return FriendLocation(
      userId: 'u1',
      name: 'Test',
      latitude: 0,
      longitude: 0,
      isNpc: npc,
      challengeCount: badge,
    );
  }

  group('WorldMarkerTapPolicy', () {
    test('global user is tappable', () {
      expect(WorldMarkerTapPolicy.canTap(user(), MapZoomLevel.global), isTrue);
    });

    test('local NPC is tappable', () {
      expect(
        WorldMarkerTapPolicy.canTap(user(npc: true), MapZoomLevel.local),
        isTrue,
      );
    });

    test('global NPC is not tappable', () {
      expect(
        WorldMarkerTapPolicy.canTap(user(npc: true), MapZoomLevel.global),
        isFalse,
      );
    });

    test('NPC nudge starts encounter on first tap', () {
      expect(
        WorldMarkerTapPolicy.npcStartsEncounterOnFirstTap(
          user(npc: true, badge: 1),
          MapZoomLevel.local,
        ),
        isTrue,
      );
    });

    test('plain NPC deselects on second tap', () {
      expect(
        WorldMarkerTapPolicy.npcDeselectOnSecondTap(
          user(npc: true),
          MapZoomLevel.local,
        ),
        isTrue,
      );
    });
  });
}
