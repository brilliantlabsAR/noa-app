import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/features/avatar/providers/hatched_avatar_gate_profile.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  const userAProfile = UserProfileDetail(
    userId: 'user-a',
    isUserOnboarded: true,
    isGenesisCompleted: true,
    avatarName: 'Nova',
  );

  const identityB = CachedUserIdentity(
    userId: 'user-b',
    email: 'b@example.com',
    name: 'Bee',
    avatarName: 'Blitz',
    avatarUrl: 'https://cdn.example.com/b.png',
    isUserOnboarded: true,
  );

  group('resolveHatchedGateProfile', () {
    test('live profile wins when it belongs to the current user', () {
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-a',
        liveProfile: userAProfile,
        readCachedProfile: () => fail('cache must not be read'),
        identity: null,
      );
      expect(result, same(userAProfile));
    });

    test('User A profile + User B id never leaks A to B', () {
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-b',
        liveProfile: userAProfile,
        readCachedProfile: () => userAProfile,
        identity: null,
      );
      expect(result, isNull);
    });

    test('logged out trusts nothing', () {
      expect(
        resolveHatchedGateProfile(
          currentUserId: null,
          liveProfile: userAProfile,
          readCachedProfile: () => userAProfile,
          identity: identityB,
        ),
        isNull,
      );
      expect(
        resolveHatchedGateProfile(
          currentUserId: '',
          liveProfile: userAProfile,
          readCachedProfile: () => userAProfile,
          identity: identityB,
        ),
        isNull,
      );
    });

    test('cached full profile bridges the async live load', () {
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-a',
        liveProfile: null,
        readCachedProfile: () => userAProfile,
        identity: null,
      );
      expect(result, same(userAProfile));
    });

    test('named hatched lean identity builds a minimal hatched profile', () {
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-b',
        liveProfile: null,
        readCachedProfile: () => null,
        identity: identityB,
      );
      expect(result, isNotNull);
      expect(result!.userId, 'user-b');
      expect(result.isGenesisCompleted, isTrue);
      expect(result.genesisState, 'hatched');
    });

    test('lean identity for a different user resolves to null', () {
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-a',
        liveProfile: null,
        readCachedProfile: () => null,
        identity: identityB,
      );
      expect(result, isNull);
    });

    test('not-yet-hatched lean identity resolves to null', () {
      const freshIdentity = CachedUserIdentity(
        userId: 'user-c',
        email: 'c@example.com',
        name: 'Cee',
        avatarUrl: '',
        isUserOnboarded: false,
      );
      final result = resolveHatchedGateProfile(
        currentUserId: 'user-c',
        liveProfile: null,
        readCachedProfile: () => null,
        identity: freshIdentity,
      );
      expect(result, isNull);
    });
  });
}
