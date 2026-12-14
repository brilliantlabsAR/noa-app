import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/user_search_ranking.dart';
import 'package:noa/models/friend_search_user.dart';

/// `username` now carries `user.name` on the server; only [name] matters.
FriendSearchUser _u(String id, String username, [String? name]) =>
    FriendSearchUser(userId: id, username: username, name: name ?? username);

List<String> _ids(List<FriendSearchUser> users) => [
  for (final u in users) u.userId,
];

void main() {
  group('userSearchMatchTier', () {
    test('starts-with on the name is tier 0; username is not searched', () {
      expect(userSearchMatchTier(_u('1', 'zed', 'Alice'), 'al'), 0);
      expect(userSearchMatchTier(_u('1', 'ALbert'), 'al'), 0);
      expect(userSearchMatchTier(_u('1', 'alvin', 'Mia'), 'al'), 2);
    });

    test('contains is tier 1, no match tier 2', () {
      expect(userSearchMatchTier(_u('1', 'x', 'Salma'), 'AL'), 1);
      expect(userSearchMatchTier(_u('1', 'bob', 'Mia'), 'al'), 2);
    });
  });

  group('filterFriendsByQuery', () {
    final friends = [
      _u('c', 'xx', 'Cal'),
      _u('b', 'albert'),
      _u('n', 'nope', 'Nope'),
      _u('a', 'yy', 'Alice'),
    ];

    test('one letter filters and ranks starts-with first, then A-Z', () {
      expect(_ids(filterFriendsByQuery(friends, 'a')), ['b', 'a', 'c']);
    });

    test('empty query returns friends unchanged', () {
      expect(_ids(filterFriendsByQuery(friends, '  ')), ['c', 'b', 'n', 'a']);
    });
  });

  group('rankUsersByQuery', () {
    test('keeps server rows with no visible match, last', () {
      final ranked = rankUsersByQuery([
        _u('x', 'other'),
        _u('c', 'malik'),
        _u('s', 'alina'),
      ], 'ali');
      expect(_ids(ranked), ['s', 'c', 'x']);
    });
  });

  group('mergeFriendAndServerResults', () {
    test('friends first, duplicates removed, server ranked', () {
      final merged = mergeFriendAndServerResults(
        friendMatches: [_u('f1', 'alfa')],
        serverUsers: [_u('s2', 'kal'), _u('f1', 'alfa'), _u('s1', 'alpha')],
        query: 'al',
      );
      expect(_ids(merged), ['f1', 's1', 's2']);
    });

    test('caps total rows at the limit', () {
      final merged = mergeFriendAndServerResults(
        friendMatches: [for (var i = 0; i < 15; i++) _u('f$i', 'al$i')],
        serverUsers: [for (var i = 0; i < 15; i++) _u('s$i', 'al$i')],
        query: 'al',
      );
      expect(merged.length, userSearchResultLimit);
      expect(merged.first.userId, 'f0');
      expect(merged[15].userId.startsWith('s'), isTrue);
    });
  });
}
