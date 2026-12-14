import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  group('CachedUserIdentity', () {
    test('fromProfile / toMinimalProfile round-trip identity fields', () {
      const profile = UserProfileDetail(
        userId: 'u1',
        email: 'a@b.com',
        name: 'Ada',
        avatarImages: AvatarImages(
          avatarId: 'u1/avatar_update.png',
          avatarVersion: 21,
          avatars: AvatarSizeUrls(medium: 'https://cdn.example/a.png'),
        ),
        isUserOnboarded: true,
      );

      final identity = CachedUserIdentity.fromProfile(profile);
      expect(identity.userId, 'u1');
      expect(identity.email, 'a@b.com');
      expect(identity.name, 'Ada');
      expect(identity.avatarUrl, 'https://cdn.example/a.png');
      expect(identity.avatarCacheKey, 'u1/avatar_update.png@21');
      expect(identity.isUserOnboarded, isTrue);

      final minimal = identity.toMinimalProfile();
      expect(minimal.userId, 'u1');
      expect(minimal.email, 'a@b.com');
      expect(minimal.name, 'Ada');
      expect(minimal.resolvedAvatarUrl, 'https://cdn.example/a.png');
      expect(minimal.resolvedAvatarCacheKey, 'u1/avatar_update.png@21');
      expect(minimal.isUserOnboarded, isTrue);
    });

    test('equality ignores equivalent snapshots', () {
      const a = CachedUserIdentity(
        userId: 'u1',
        email: 'a@b.com',
        name: 'Ada',
        avatarUrl: 'https://cdn.example/a.png',
        avatarCacheKey: 'u1/a.png@1',
        isUserOnboarded: true,
      );
      const b = CachedUserIdentity(
        userId: 'u1',
        email: 'a@b.com',
        name: 'Ada',
        avatarUrl: 'https://cdn.example/a.png',
        avatarCacheKey: 'u1/a.png@1',
        isUserOnboarded: true,
      );
      const c = CachedUserIdentity(
        userId: 'u1',
        email: 'a@b.com',
        name: 'Ada',
        avatarUrl: 'https://cdn.example/b.png',
        avatarCacheKey: 'u1/b.png@2',
        isUserOnboarded: true,
      );

      expect(a, equals(b));
      expect(a, isNot(equals(c)));
    });

    test('fromJson / toJson is stable', () {
      const original = CachedUserIdentity(
        userId: 'u2',
        email: 'x@y.com',
        name: 'Noa',
        avatarUrl: '',
        isUserOnboarded: false,
      );
      final restored = CachedUserIdentity.fromJson(original.toJson());
      expect(restored, equals(original));
    });
  });
}
