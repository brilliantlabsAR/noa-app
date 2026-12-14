import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';

void main() {
  test('blocked either way reads as "can\'t add", never who blocked', () {
    expect(
      friendRequestFailureMessage(
        const FriendServiceException('blocked', statusCode: 403),
      ),
      "You can't add this person.",
    );
  });

  test('already friends and unknown errors', () {
    expect(
      friendRequestFailureMessage(
        const FriendServiceException('already_friends', statusCode: 409),
      ),
      "You're already friends.",
    );
    expect(
      friendRequestFailureMessage(StateError('x')),
      "Couldn't send the friend request. Please try again.",
    );
  });
}
