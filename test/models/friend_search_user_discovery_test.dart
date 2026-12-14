import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/models/friend_search_user.dart';

void main() {
  group('FriendSearchUser.fromJson discovery fields', () {
    test('parses growth, genesis, and challengeCount', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'u1',
        'username': 'alice',
        'growth': 1200,
        'isGenesisCompleted': false,
        'genesisOnboardingStep': 3,
        'challengeCount': 2,
      });

      expect(user.growth, 1200);
      expect(user.isGenesisCompleted, isFalse);
      expect(user.genesisOnboardingStep, 3);
      expect(user.challengeCount, 2);
    });

    test('parses snake_case and string challengeCount', () {
      final snake = FriendSearchUser.fromJson({
        'user_id': 'npc-1',
        'username': 'binky',
        'is_npc': true,
        'challenge_count': 1,
      });
      final asString = FriendSearchUser.fromJson({
        'userId': 'u-string',
        'username': 'alice',
        'challengeCount': '3',
      });
      expect(snake.challengeCount, 1);
      expect(asString.challengeCount, 3);
    });

    test('clamps genesisOnboardingStep to 0–4', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'u2',
        'username': 'bob',
        'genesisOnboardingStep': 99,
      });

      expect(user.genesisOnboardingStep, 4);
    });

    test('defaults missing optional discovery fields', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'u3',
        'username': 'carol',
      });

      expect(user.growth, isNull);
      expect(user.isGenesisCompleted, isFalse);
      expect(user.genesisOnboardingStep, 0);
      expect(user.challengeCount, 0);
    });

    test('maps Django requestStatus accepted to friends', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'c3d4e5f60718293a4b5c',
        'username': 'Alpha',
        'requestStatus': 'accepted',
      });

      expect(user.requestStatus, 'accepted');
      expect(user.relationship, FriendRequestStatus.friends);
    });

    test('withRelationship uses API requestStatus strings', () {
      const user = FriendSearchUser(
        userId: 'u1',
        username: 'alice',
        requestStatus: 'pending_sent',
      );

      expect(
        user.withRelationship(FriendRequestStatus.friends).requestStatus,
        'accepted',
      );
      expect(
        user.withRelationship(FriendRequestStatus.none).requestStatus,
        'none',
      );
    });

    test('maps pending_received from users API', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'u2',
        'username': 'bob',
        'requestStatus': 'pending_received',
      });

      expect(user.relationship, FriendRequestStatus.pendingReceived);
    });
  });

  test('parses leaderboard sample wins losses growth location traits', () {
    final user = FriendSearchUser.fromJson({
      'userId': 'a1b2c3d4e5f60718293a',
      'username': 'alice',
      'name': 'Alice',
      'avatar': 'https://storage.googleapis.com/...',
      'avatarName': 'alice_avatar',
      'requestStatus': 'accepted',
      'friendRequestId': null,
      'growth': 1200,
      'rank': 15,
      'wins': 10,
      'losses': 4,
      'strengths': ['Observant', 'Agile'],
      'liabilities': ['Tired', 'Grumpy'],
      'essence': 'Observational urban scavenger',
      'theme': 'light',
      'profile': 'A curious explorer',
      'encounters': 'Latest encounter summary',
      'isGenesisCompleted': true,
      'genesisOnboardingStep': 7,
      'challengeCount': 2,
      'location': {'latitude': 28.5140364, 'longitude': -80.7660166},
      'is_npc': false,
    });

    expect(user.userId, 'a1b2c3d4e5f60718293a');
    expect(user.displayName, 'Alice');
    expect(user.growth, 1200);
    expect(user.rank, 15);
    expect(user.wins, 10);
    expect(user.losses, 4);
    expect(user.relationship, FriendRequestStatus.friends);
    expect(user.latitude, closeTo(28.5140364, 0.0001));
    expect(user.longitude, closeTo(-80.7660166, 0.0001));
    expect(user.isNpc, isFalse);
    expect(user.challengeCount, 2);
  });
  group('resolveWorldMarkerAvatar', () {
    test('incomplete genesis with URL still uses network on map', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: false,
        genesisOnboardingStep: 3,
        avatarUrl: 'https://cdn.example/avatar.png',
      );

      expect(resolved.useAsset, isFalse);
      expect(resolved.networkUrl, 'https://cdn.example/avatar.png');
    });

    test('incomplete genesis without URL uses embryo stage asset', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: false,
        genesisOnboardingStep: 3,
        avatarUrl: null,
      );

      expect(resolved.useAsset, isTrue);
      expect(resolved.assetPath, 'assets/images/embryo/stage_3.png');
      expect(resolved.networkUrl, isNull);
    });

    test('completed genesis with URL uses network', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 0,
        avatarUrl: 'https://cdn.example/avatar.png',
      );

      expect(resolved.useAsset, isFalse);
      expect(resolved.networkUrl, 'https://cdn.example/avatar.png');
    });

    test('completed genesis without URL does not use embryo asset', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 5,
        avatarUrl: null,
      );

      expect(resolved.useAsset, isFalse);
      expect(resolved.networkUrl, isNull);
    });

    test('step 0 and final embryo paths', () {
      expect(
        resolveWorldMarkerAvatar(
          isGenesisCompleted: false,
          genesisOnboardingStep: 0,
        ).assetPath,
        'assets/images/embryo/stage_0.png',
      );
      expect(
        resolveWorldMarkerAvatar(
          isGenesisCompleted: false,
          genesisOnboardingStep: 4,
        ).assetPath,
        'assets/images/embryo/stage_4.png',
      );
    });

    test('NPC URL without id/version gets synthetic npc:slug@1', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 0,
        avatarUrl: 'https://cdn.example/binky.png',
        isNpc: true,
        npcSlug: 'binky',
      );

      expect(resolved.useNetwork, isTrue);
      expect(resolved.cacheKey, 'npc:binky@1');
    });

    test('NPC without URL uses embryo asset', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 0,
        avatarUrl: null,
        isNpc: true,
        npcSlug: 'binky',
      );

      expect(resolved.useAsset, isTrue);
      expect(resolved.cacheKey, isNull);
    });

    test('human URL without id/version has no cache key', () {
      final resolved = resolveWorldMarkerAvatar(
        isGenesisCompleted: true,
        genesisOnboardingStep: 0,
        avatarUrl: 'https://cdn.example/human.png',
        isNpc: false,
      );

      expect(resolved.networkUrl, 'https://cdn.example/human.png');
      expect(resolved.cacheKey, isNull);
      expect(resolved.useNetwork, isFalse);
    });
  });

  group('FriendSearchUser local WS avatar_id snake_case', () {
    test('parses NPC avatar_id and avatar_version from placements', () {
      final user = FriendSearchUser.fromJson({
        'user_id': 'b7c6a5e6-a810-413d-8a6a-594dde0e32e2',
        'username': 'baby_cthulhu',
        'name': 'Baby Cthulhu',
        'avatar_name': 'baby_cthulhu',
        'avatar': 'https://storage.googleapis.com/bucket/storage/npc/BabyCthulhu_fights.png?sig=1',
        'avatar_id': 'storage/npc/BabyCthulhu_fights.png',
        'avatar_version': 1,
        'is_npc': true,
        'challengeCount': 0,
      });

      expect(user.avatarId, 'storage/npc/BabyCthulhu_fights.png');
      expect(user.avatarVersion, 1);
      expect(user.avatarCacheKey, 'storage/npc/BabyCthulhu_fights.png@1');
    });

    test('parses nearby human avatar_id and string avatar_version', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'a1b2c3d4e5f600112233',
        'username': 'player_two',
        'avatar': 'https://storage.googleapis.com/x/storage/avatars/u/avatar_update.png?sig=1',
        'avatar_id': 'storage/avatars/a1b2c3d4e5f600112233/avatar_update.png',
        'avatar_version': '6',
        'isGenesisCompleted': true,
        'is_npc': false,
      });

      expect(
        user.avatarId,
        'storage/avatars/a1b2c3d4e5f600112233/avatar_update.png',
      );
      expect(user.avatarVersion, 6);
      expect(
        user.avatarCacheKey,
        'storage/avatars/a1b2c3d4e5f600112233/avatar_update.png@6',
      );
    });
  });

  group('FriendSearchUser soft NPC avatar_name', () {
    test('parses avatar_name snake_case for local placements', () {
      final user = FriendSearchUser.fromJson({
        'user_id': 'npc-1',
        'username': 'binky',
        'avatar_name': 'binky',
        'avatar': 'https://cdn.example/binky.png',
        'is_npc': true,
      });

      expect(user.avatarName, 'binky');
      expect(user.isNpc, isTrue);
      expect(user.avatar, 'https://cdn.example/binky.png');
      expect(user.avatarId, isNull);
      expect(user.avatarVersion, isNull);
    });
  });

  group('withChallengeCount', () {
    test('bumps count and is identity when unchanged', () {
      const base = FriendSearchUser(
        userId: 'baby_cthulhu',
        username: 'Baby Cthulhu',
        isNpc: true,
      );
      expect(base.challengeCount, 0);
      final bumped = base.withChallengeCount(1);
      expect(bumped.challengeCount, 1);
      expect(identical(base.withChallengeCount(0), base), isTrue);
    });
  });
}
