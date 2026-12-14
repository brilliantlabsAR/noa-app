import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/users_discover_filter.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  const alice = FriendSearchUser(
    userId: 'u1',
    username: 'alice',
    name: 'Alice',
    requestStatus: 'none',
  );

  const bob = FriendSearchUser(
    userId: 'u2',
    username: 'bob',
    requestStatus: 'pending_sent',
  );

  group('applyDiscoverRelationshipOverrides', () {
    test('patches matching users only', () {
      final patched = applyDiscoverRelationshipOverrides(
        const [alice, bob],
        {'u1': FriendRequestStatus.friends},
      );

      expect(patched[0].relationship, FriendRequestStatus.friends);
      expect(patched[1].relationship, FriendRequestStatus.pendingSent);
    });
  });

  group('filterUsersDiscover', () {
    test('filters by display name (username is not searched)', () {
      final filtered = filterUsersDiscover(const [alice, bob], 'ali');
      expect(filtered, [alice]);
    });
  });
}
