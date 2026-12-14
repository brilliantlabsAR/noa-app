import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  group('mapMarkerHasNudge', () {
    test('session challengeCount shows a nudge', () {
      expect(
        mapMarkerHasNudge(
          relationship: FriendRequestStatus.none,
          challengeCount: 1,
        ),
        isTrue,
      );
    });

    test('zero challengeCount is not a nudge', () {
      expect(
        mapMarkerHasNudge(
          relationship: FriendRequestStatus.friends,
          challengeCount: 0,
        ),
        isFalse,
      );
    });

    test('pending challenge id is a nudge before WS count arrives', () {
      expect(
        mapMarkerHasNudge(
          relationship: FriendRequestStatus.friends,
          challengeCount: 0,
          pendingChallengeId: 'ch-1',
        ),
        isTrue,
      );
    });

    test('cleared pending id is not a nudge', () {
      expect(
        mapMarkerHasNudge(
          relationship: FriendRequestStatus.friends,
          challengeCount: 0,
          pendingChallengeId: '  ',
        ),
        isFalse,
      );
    });

    test('incoming friend request is a nudge without inbox count', () {
      expect(
        mapMarkerHasNudge(
          relationship: FriendRequestStatus.pendingReceived,
          challengeCount: 0,
        ),
        isTrue,
      );
    });
  });
}
