import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/models/api/avatar_images.dart';

void main() {
  group('buildAvatarCacheKey', () {
    test('builds id@version', () {
      expect(
        buildAvatarCacheKey('69cc/avatar_update.png', 21),
        '69cc/avatar_update.png@21',
      );
    });

    test('returns null when id or version missing', () {
      expect(buildAvatarCacheKey('', 21), isNull);
      expect(buildAvatarCacheKey('id', null), isNull);
      expect(buildAvatarCacheKey(null, 1), isNull);
    });
  });

  group('resolveMapMarkerCacheKey', () {
    test('uses real avatarId@version when backend sends both', () {
      expect(
        resolveMapMarkerCacheKey(
          avatarId: 'u/a.png',
          avatarVersion: 3,
          isNpc: true,
          npcSlug: 'binky',
        ),
        'u/a.png@3',
      );
    });

    test('human without id/version stays null (no URL invent)', () {
      expect(resolveMapMarkerCacheKey(isNpc: false, npcSlug: 'binky'), isNull);
    });

    test('NPC without id gets synthetic npc:slug@1', () {
      expect(
        resolveMapMarkerCacheKey(isNpc: true, npcSlug: 'Binky'),
        'npc:binky@1',
      );
    });

    test('NPC without slug stays null', () {
      expect(resolveMapMarkerCacheKey(isNpc: true), isNull);
    });
  });

  group('AvatarImages', () {
    test('parses medium url and cache key', () {
      final images = AvatarImages.fromJson({
        'avatarId': '69cc/avatar_update.png',
        'avatarVersion': 21,
        'avatars': {
          'medium': 'https://storage.googleapis.com/x.png?X-Goog-Signature=aaa',
          'small': 'https://storage.googleapis.com/x_128.png?sig=1',
        },
      });

      expect(images.cacheKey, '69cc/avatar_update.png@21');
      expect(images.mediumUrl, contains('x.png'));
      expect(images.mediumUrl, isNot(contains('x_128')));
    });

    test('cache key ignores signed URL churn', () {
      final a = AvatarImages.fromJson({
        'avatarId': 'u/a.png',
        'avatarVersion': 3,
        'avatars': {'medium': 'https://cdn.example/a.png?X-Goog-Signature=old'},
      });
      final b = AvatarImages.fromJson({
        'avatarId': 'u/a.png',
        'avatarVersion': 3,
        'avatars': {'medium': 'https://cdn.example/a.png?X-Goog-Signature=new'},
      });
      expect(a.cacheKey, b.cacheKey);
      expect(a.mediumUrl, isNot(equals(b.mediumUrl)));
    });
  });

  group('AvatarPosesResponse', () {
    test('reads happy_bust medium and pose cache key', () {
      final poses = AvatarPosesResponse.fromJson({
        'avatarId': '69cc/avatar_genesis.png',
        'avatarVersion': 1,
        'avatars': {
          'happy_bust': {
            'medium': 'https://storage.googleapis.com/happy_256.png?X-Goog-Signature=x',
            'small': 'https://storage.googleapis.com/happy_128.png?sig=y',
          },
          'win': {'medium': 'https://storage.googleapis.com/win_256.png?sig=z'},
        },
      });

      expect(poses.cacheKey, '69cc/avatar_genesis.png@1');
      expect(poses.happyBustCacheKey, '69cc/avatar_genesis.png@1:happy_bust');
      expect(poses.happyBustMediumUrl, contains('happy_256'));
    });
  });

  group('mini-app card picture key', () {
    test('happy-bust key never equals the full-body key', () {
      expect(buildHappyBustCacheKey('a1', 3), 'a1@3:happy_bust');
      expect(
        buildHappyBustCacheKey('a1', 3),
        isNot(buildAvatarCacheKey('a1', 3)),
      );
      expect(buildHappyBustCacheKey('', 3), isNull);
    });

    test('the card uses the server key, else builds the same one', () {
      final withKey = parseProgramFromMap({
        'name': 'App',
        'authorAvatarId': 'a1',
        'authorAvatarVersion': 3,
        'authorAvatarCacheKey': 'a1@3:happy_bust',
      }, 'p1');
      expect(withKey.authorAvatarCacheKey, 'a1@3:happy_bust');
      final older = parseProgramFromMap({
        'name': 'App',
        'authorAvatarId': 'a1',
        'authorAvatarVersion': 3,
      }, 'p2');
      expect(older.authorAvatarCacheKey, isNull);
    });
  });
}
