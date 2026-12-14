import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';

void main() {
  test('splits pending requests by direction and reads blocked users', () {
    final extras = parseFriendExtras({
      'count': 1,
      'next': null,
      'previous': null,
      'results': [
        {'userId': 'u1', 'name': 'Alice', 'requestStatus': 'accepted'},
      ],
      'pending_requests': [
        {
          'userId': 'u2',
          'name': 'Bob',
          'requestStatus': 'pending_received',
          'friendRequestId': 42,
        },
        {
          'userId': 'u3',
          'name': 'Charlie',
          'requestStatus': 'pending_sent',
          'friendRequestId': 43,
        },
      ],
      'blocked_users': [
        {'userId': 'u4', 'name': 'Dana', 'requestStatus': 'blocked'},
      ],
    });
    expect(extras.received.map((u) => u.userId), ['u2']);
    expect(extras.received.single.friendRequestId, '42');
    expect(extras.sent.map((u) => u.userId), ['u3']);
    expect(extras.blocked.map((u) => u.userId), ['u4']);
  });

  test('a backend without the lists gives empty sections', () {
    final extras = parseFriendExtras({'count': 0, 'results': []});
    expect(extras.received, isEmpty);
    expect(extras.sent, isEmpty);
    expect(extras.blocked, isEmpty);
  });
}
