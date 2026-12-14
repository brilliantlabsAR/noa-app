import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/storage/cached_user_identity_store.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  test('identity from identical profiles is equal (skip update)', () {
    const images = AvatarImages(
      avatarId: 'u1/a.png',
      avatarVersion: 1,
      avatars: AvatarSizeUrls(medium: 'https://cdn/a.png'),
    );
    const a = UserProfileDetail(
      userId: 'u1',
      email: 'a@b.com',
      name: 'Ada',
      avatarImages: images,
      isUserOnboarded: true,
    );
    const b = UserProfileDetail(
      userId: 'u1',
      email: 'a@b.com',
      name: 'Ada',
      avatarImages: images,
      isUserOnboarded: true,
    );

    expect(
      CachedUserIdentity.fromProfile(a),
      equals(CachedUserIdentity.fromProfile(b)),
    );
  });

  test('identity changes when email changes', () {
    const a = UserProfileDetail(userId: 'u1', email: 'a@b.com', name: 'Ada');
    const b = UserProfileDetail(userId: 'u1', email: 'c@d.com', name: 'Ada');
    expect(
      CachedUserIdentity.fromProfile(a),
      isNot(equals(CachedUserIdentity.fromProfile(b))),
    );
  });
}
