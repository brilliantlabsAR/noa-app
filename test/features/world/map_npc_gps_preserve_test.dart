import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  FriendSearchUser npc(String id, {required double lat, required double lng}) {
    return FriendSearchUser(
      userId: id,
      username: id,
      name: id,
      latitude: lat,
      longitude: lng,
      isNpc: true,
      isGenesisCompleted: true,
    );
  }

  test('preserves real Local GPS — Golden Child stays ~56 m from user', () {
    const userLat = 28.504170;
    const userLng = -80.773429;
    final users = [
      npc('golden', lat: 28.5037071, lng: -80.7732613),
      npc('marla', lat: 28.505296, lng: -80.770723),
      npc('eden', lat: 28.5067947, lng: -80.7708894),
      npc('milton', lat: 28.5004187, lng: -80.7733978),
    ];

    final markers = buildFriendLocationsFromUsers(
      users,
      overrides: const {},
      challengeOverrides: const {},
    );

    final golden = markers.firstWhere((f) => f.userId == 'golden');
    final eden = markers.firstWhere((f) => f.userId == 'eden');

    final goldenDist = Geolocator.distanceBetween(
      userLat,
      userLng,
      golden.latitude,
      golden.longitude,
    );
    final edenDist = Geolocator.distanceBetween(
      userLat,
      userLng,
      eden.latitude,
      eden.longitude,
    );

    // Must match WS coords — not the old ~150 km separation scramble.
    expect(goldenDist, lessThan(80));
    expect(edenDist, greaterThan(200));
    expect(goldenDist, lessThan(edenDist));
    expect(golden.latitude, closeTo(28.5037071, 0.00005));
    expect(golden.longitude, closeTo(-80.7732613, 0.00005));
  });
}
