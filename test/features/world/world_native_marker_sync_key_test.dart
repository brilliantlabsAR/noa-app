import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/services/world_native_marker_controller.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  FriendLocation pin({
    FriendRequestStatus relationship = FriendRequestStatus.friends,
    String? pendingChallengeId,
  }) {
    return FriendLocation(
      userId: 'u1',
      name: 'Test',
      latitude: 1,
      longitude: 2,
      relationship: relationship,
      pendingChallengeId: pendingChallengeId,
    );
  }

  FriendSearchUser pileUser(String requestStatus) {
    return FriendSearchUser(
      userId: 'u1',
      username: 'u1',
      requestStatus: requestStatus,
    );
  }

  group('WorldNativeMarkerController sync fingerprints', () {
    test('accepting a friend request changes the solo pin key', () {
      expect(
        WorldNativeMarkerController.friendSyncFingerprint(
          pin(relationship: FriendRequestStatus.pendingReceived),
        ),
        isNot(
          WorldNativeMarkerController.friendSyncFingerprint(
            pin(relationship: FriendRequestStatus.friends),
          ),
        ),
      );
    });

    test('a pending challenge clearing changes the solo pin key', () {
      expect(
        WorldNativeMarkerController.friendSyncFingerprint(
          pin(pendingChallengeId: 'c1'),
        ),
        isNot(WorldNativeMarkerController.friendSyncFingerprint(pin())),
      );
    });

    test('accepting a friend request changes the cluster avatar key', () {
      expect(
        WorldNativeMarkerController.clusterUserSyncFingerprint(
          pileUser('pending_received'),
        ),
        isNot(
          WorldNativeMarkerController.clusterUserSyncFingerprint(
            pileUser('accepted'),
          ),
        ),
      );
    });
  });
}
