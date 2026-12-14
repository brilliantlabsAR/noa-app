import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/models/friend_search_user.dart';

const _full =
    'https://storage.googleapis.com/b/storage/npc/n1/npc_non_combat_base.png?sig=a';
const _thumb =
    'https://storage.googleapis.com/b/storage/npc/n1/npc_non_combat_base_256.png?sig=a';
const _thumbId = 'storage/npc/n1/npc_non_combat_base_256.png';

Map<String, dynamic> _placement({String? thumb, String? thumbId}) => {
  'user_id': 'n1',
  'username': 'nixie',
  'avatar_name': 'nixie',
  'avatar': _full,
  'avatar_id': 'storage/npc/n1/npc_non_combat_base.png',
  'avatar_thumb': thumb,
  'avatar_thumb_id': thumbId,
  'location': {'latitude': -33.79, 'longitude': 151.17},
  'is_npc': true,
};

WorldMarkerAvatar _pinFor(FriendSearchUser u) {
  final f = friendLocationFromSearchUser(u);
  return resolveWorldMarkerAvatar(
    isGenesisCompleted: f.isGenesisCompleted,
    genesisOnboardingStep: f.genesisOnboardingStep,
    avatarUrl: f.avatar,
    avatarId: f.avatarId,
    avatarVersion: f.avatarVersion,
    userId: f.userId,
    isNpc: f.isNpc,
    npcSlug: f.profileSlug ?? f.name,
    npcThumbUrl: f.avatarThumb,
    npcThumbId: f.avatarThumbId,
  );
}

void main() {
  test('placement with avatar_thumb → pin draws the thumb under its id', () {
    final u = FriendSearchUser.fromJson(
      _placement(thumb: _thumb, thumbId: _thumbId),
    );
    expect(u.avatarThumb, _thumb);
    expect(u.avatarThumbId, _thumbId);
    expect(u.avatar, _full);

    final pin = _pinFor(u);
    expect(pin.networkUrl, _thumb);
    expect(pin.cacheKey, 'thumb:$_thumbId');
  });

  test('null avatar_thumb → pin falls back to the full avatar', () {
    final u = FriendSearchUser.fromJson(_placement());
    expect(u.avatarThumb, isNull);

    final pin = _pinFor(u);
    expect(pin.networkUrl, _full);
    expect(pin.cacheKey, 'npc:nixie@1');
  });

  test('profile card (no thumb passed) keeps the full avatar', () {
    final resolved = resolveWorldMarkerAvatar(
      isGenesisCompleted: true,
      genesisOnboardingStep: 0,
      avatarUrl: _full,
      isNpc: true,
      npcSlug: 'nixie',
    );
    expect(resolved.networkUrl, _full);
    expect(resolved.cacheKey, 'npc:nixie@1');
  });

  test('a player is never drawn from a thumb', () {
    final resolved = resolveWorldMarkerAvatar(
      isGenesisCompleted: true,
      genesisOnboardingStep: 0,
      avatarUrl: _full,
      userId: 'u1',
      npcThumbUrl: _thumb,
      npcThumbId: _thumbId,
    );
    expect(resolved.networkUrl, _full);
  });

  test('presence JSON round-trip keeps the thumb', () {
    final u = FriendSearchUser.fromJson(
      _placement(thumb: _thumb, thumbId: _thumbId),
    );
    final back = FriendSearchUser.fromJson(u.toPresenceJson());
    expect(back.avatarThumb, _thumb);
    expect(back.avatarThumbId, _thumbId);
    expect(back.presenceEquals(u), isTrue);
  });

  test('re-signed thumb URL alone is not an identity change', () {
    final a = FriendSearchUser.fromJson(
      _placement(thumb: _thumb, thumbId: _thumbId),
    );
    final b = FriendSearchUser.fromJson(
      _placement(thumb: '$_thumb&resigned=1', thumbId: _thumbId),
    );
    expect(a.presenceIdentityEquals(b), isTrue);
    expect(a.presenceEquals(b), isFalse);
  });

  test('challenge-count patch keeps the thumb', () {
    final u = FriendSearchUser.fromJson(
      _placement(thumb: _thumb, thumbId: _thumbId),
    ).withChallengeCount(1);
    expect(u.avatarThumb, _thumb);
    expect(u.avatarThumbId, _thumbId);
  });
}
