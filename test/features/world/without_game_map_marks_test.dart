import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  test('game features off: NPCs leave the map, friends lose the PvP nudge', () {
    const friend = FriendSearchUser(
      userId: 'friend',
      username: 'friend',
      challengeCount: 1,
    );
    const npc = FriendSearchUser(
      userId: 'npc',
      username: 'baker',
      isNpc: true,
      challengeCount: 1,
    );
    const ownShadow = FriendSearchUser(
      userId: 'shadow',
      username: 'shadow',
      isNpc: true,
      pendingShadowId: 's1',
    );

    final out = withoutGameMapMarks([friend, npc, ownShadow]);

    expect(out.map((u) => u.userId), ['friend']);
    expect(out.single.challengeCount, 0);
  });
}
