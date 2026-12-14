import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';

void main() {
  group('ensureSelfMapMarker', () {
    test('inserts self when id and coords are present', () {
      final out = ensureSelfMapMarker(
        const [],
        userId: 'me',
        name: 'Me',
        latitude: 28.6,
        longitude: 77.2,
      );
      expect(out.length, 1);
      expect(out.first.userId, 'me');
      expect(out.first.latitude, 28.6);
      expect(out.first.longitude, 77.2);
    });

    test('returns others unchanged when coords missing', () {
      final others = [
        const FriendLocation(userId: 'a', name: 'A', latitude: 1, longitude: 2),
      ];
      final out = ensureSelfMapMarker(
        others,
        userId: 'me',
        name: 'Me',
        latitude: null,
        longitude: null,
      );
      expect(out, same(others));
    });

    test('overrides existing self row', () {
      final out = ensureSelfMapMarker(
        [
          const FriendLocation(
            userId: 'me',
            name: 'Old',
            latitude: 0,
            longitude: 0,
          ),
          const FriendLocation(
            userId: 'a',
            name: 'A',
            latitude: 1,
            longitude: 2,
          ),
        ],
        userId: 'me',
        name: 'Me',
        latitude: 28.6,
        longitude: 77.2,
      );
      expect(out.map((e) => e.userId).toList(), ['me', 'a']);
      expect(out.first.latitude, 28.6);
    });
  });

  group('omitSelfMapMarker', () {
    test('drops the current user and keeps peers', () {
      final out = omitSelfMapMarker([
        const FriendLocation(
          userId: 'me',
          name: 'Me',
          latitude: 1,
          longitude: 2,
        ),
        const FriendLocation(userId: 'a', name: 'A', latitude: 3, longitude: 4),
      ], userId: 'me');
      expect(out.map((e) => e.userId).toList(), ['a']);
    });
  });
}

// ,!GATT_SUCCESS, !onMethodCall, !onCharacteristicWrite, !onCharacteristicChanged,!AudioCapabilities, !xyz.brilliant.noa, !StagenieCore ,!OrtCompiledModule, !MainActivity, !D/[FBP-Android](30683): [FBP] onCharacteristicChanged:, !chr
