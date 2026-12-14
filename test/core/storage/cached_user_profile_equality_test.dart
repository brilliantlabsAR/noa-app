import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/api/avatar_images.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  test('identical full profiles compare equal (skip MMKV write)', () {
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
      level: 2,
      isUserOnboarded: true,
    );
    const b = UserProfileDetail(
      userId: 'u1',
      email: 'a@b.com',
      name: 'Ada',
      avatarImages: images,
      level: 2,
      isUserOnboarded: true,
    );
    expect(a, equals(b));
  });

  test('xp-only change is unequal (MMKV write + profile rebuild, identity may skip)', () {
    const a = UserProfileDetail(
      userId: 'u1',
      email: 'a@b.com',
      name: 'Ada',
      growth: 100,
    );
    const b = UserProfileDetail(
      userId: 'u1',
      email: 'a@b.com',
      name: 'Ada',
      growth: 250,
    );
    expect(a, isNot(equals(b)));
  });
}
