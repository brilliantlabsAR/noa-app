import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';

void main() {
  const npc = FriendLocation(
    userId: 'npc-1',
    name: 'Foxy',
    latitude: 28.5,
    longitude: 77.2,
    isActive: true,
    isNpc: true,
  );

  test('an NPC in reach gets the !, unless the player made it', () {
    expect(npcInReach(npc: npc, viewerLat: 28.5, viewerLng: 77.2), isTrue);
    expect(
      npcInReach(
        npc: npc,
        viewerLat: 28.5,
        viewerLng: 77.2,
        ownNpcIds: {'npc-1'},
      ),
      isFalse,
    );
    expect(
      npcIdsInReach(
        [npc],
        viewerLat: 28.5,
        viewerLng: 77.2,
        ownNpcIds: {'npc-1'},
      ),
      isEmpty,
    );
  });
}
