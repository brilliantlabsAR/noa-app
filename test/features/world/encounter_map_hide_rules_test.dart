import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/encounter_map_hide_rules.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  group('EncounterMapHideRules', () {
    test('keysFrom includes pvp, slug, and name variants', () {
      final keys = EncounterMapHideRules.keysFrom(
        pvpOpponentId: 'User-1',
        pveProfileSlug: 'Golden_Child',
        opponentName: 'Golden Child',
      );
      expect(keys.contains('user-1'), isTrue);
      expect(keys.contains('golden_child'), isTrue);
      expect(keys.contains('golden child'), isTrue);
    });

    test('filterFriends removes matching NPC', () {
      final friends = [
        const FriendLocation(
          userId: 'golden_child',
          name: 'Golden Child',
          latitude: 1,
          longitude: 2,
          isNpc: true,
        ),
        const FriendLocation(
          userId: 'other',
          name: 'Other',
          latitude: 3,
          longitude: 4,
        ),
      ];
      final keys = EncounterMapHideRules.keysFrom(
        pveProfileSlug: 'golden_child',
      );
      final out = EncounterMapHideRules.filterFriends(friends, keys);
      expect(out.map((e) => e.userId), ['other']);
    });

    test('filterClusters drops opponent-only fans', () {
      const cluster = MapPresenceCluster(
        cellId: 'c1',
        count: 2,
        latitude: 1,
        longitude: 2,
        representatives: [
          FriendSearchUser(userId: 'opp', username: 'opp'),
          FriendSearchUser(userId: 'keep', username: 'keep'),
        ],
      );
      final keys = EncounterMapHideRules.keysFrom(pvpOpponentId: 'opp');
      final out = EncounterMapHideRules.filterClusters([cluster], keys);
      expect(out.length, 1);
      expect(out.first.representatives.map((e) => e.userId), ['keep']);
    });
  });
}
