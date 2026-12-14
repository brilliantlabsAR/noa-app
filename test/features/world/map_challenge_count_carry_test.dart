import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/utils/map_challenge_count_carry.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  test('finds the faces that left challengeCount out', () {
    final missing = MapChallengeCountCarry.missingIn(
      users: [
        {'userId': 'solo', 'challengeCount': 0},
        {'userId': 'soloNoCount'},
      ],
      clusters: [
        {
          'cellId': 'c',
          'representatives': [
            {'userId': 'friend'},
            {'userId': 'stranger', 'challengeCount': 0},
            {'user_id': 'snake', 'challenge_count': 1},
          ],
        },
      ],
    );
    expect(missing, {'soloNoCount', 'friend'});
  });

  test('a friend with no count keeps the last "!"; a sent 0 clears it', () {
    const last = {'friend': 1, 'cleared': 1};
    const reply = [
      MapPresenceCluster(
        cellId: 'c',
        count: 3,
        latitude: 1,
        longitude: 2,
        representatives: [
          FriendSearchUser(userId: 'friend', username: 'f'),
          FriendSearchUser(userId: 'cleared', username: 'c'),
          FriendSearchUser(userId: 'new', username: 'n'),
        ],
        memberCellIds: ['c', 'd'],
      ),
    ];
    final carried = MapChallengeCountCarry.clusters(reply, {
      'friend',
      'new',
    }, last).single;
    expect(carried.representatives.map((u) => u.challengeCount), [1, 0, 0]);
    expect(carried.memberCellIds, ['c', 'd']);
    expect(carried.count, 3);
  });

  test('last counts come from stored piles and solos', () {
    final known = MapChallengeCountCarry.known(
      const [
        FriendSearchUser(userId: 'solo', username: 's', challengeCount: 1),
      ],
      const [
        MapPresenceCluster(
          cellId: 'c',
          count: 1,
          latitude: 0,
          longitude: 0,
          representatives: [
            FriendSearchUser(userId: 'rep', username: 'r', challengeCount: 1),
          ],
        ),
      ],
    );
    expect(known, {'rep': 1, 'solo': 1});
  });
}
