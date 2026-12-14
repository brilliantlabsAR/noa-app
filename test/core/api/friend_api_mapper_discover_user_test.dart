import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/friend_api_mapper.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  test('parseDiscoverUserJson accepts flat user object', () {
    final user = parseDiscoverUserJson({
      'userId': 'u1',
      'username': 'alice',
      'requestStatus': 'accepted',
      'challengeCount': 1,
    });

    expect(user.userId, 'u1');
    expect(user.username, 'alice');
    expect(user.relationship, FriendRequestStatus.friends);
    expect(user.challengeCount, 1);
  });

  test('parseDiscoverUserJson accepts nested user wrapper', () {
    final user = parseDiscoverUserJson({
      'user': {'userId': 'u2', 'username': 'bob', 'isGenesisCompleted': true},
    });

    expect(user.userId, 'u2');
    expect(user.isGenesisCompleted, isTrue);
  });
}
