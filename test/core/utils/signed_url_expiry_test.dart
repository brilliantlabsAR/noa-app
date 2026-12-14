import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/signed_url_expiry.dart';
import 'package:noa/widgets/remote_network_image.dart';

void main() {
  const v4 =
      'https://storage.googleapis.com/example-bucket/storage/npc/Juno.png'
      '?X-Goog-Algorithm=GOOG4-RSA-SHA256'
      '&X-Goog-Credential=svc%2F20261006%2Fauto%2Fstorage%2Fgoog4_request'
      '&X-Goog-Date=20261006T113640Z'
      '&X-Goog-Expires=3600'
      '&X-Goog-SignedHeaders=host'
      '&X-Goog-Signature=abc123';

  group('signedUrlExpiresAt', () {
    test('V4 = X-Goog-Date + X-Goog-Expires (UTC)', () {
      expect(signedUrlExpiresAt(v4), DateTime.utc(2026, 10, 6, 12, 36, 40));
    });

    test('V2 = Expires unix seconds', () {
      expect(
        signedUrlExpiresAt(
          'https://storage.googleapis.com/b/o.png?GoogleAccessId=x'
          '&Expires=1791286600&Signature=y',
        ),
        DateTime.fromMillisecondsSinceEpoch(1791286600000, isUtc: true),
      );
    });

    test('unsigned or malformed → null', () {
      expect(signedUrlExpiresAt('https://cdn.example.com/a.png'), isNull);
      expect(
        signedUrlExpiresAt(
          'https://x/a.png?X-Goog-Date=bad&X-Goog-Expires=3600',
        ),
        isNull,
      );
      expect(signedUrlExpiresAt(''), isNull);
    });
  });

  group('isSignedUrlExpired', () {
    test('valid well before expiry', () {
      expect(
        isSignedUrlExpired(v4, now: DateTime.utc(2026, 10, 6, 11, 40)),
        isFalse,
      );
    });

    test('expired inside the 1 min margin and after expiry', () {
      expect(
        isSignedUrlExpired(v4, now: DateTime.utc(2026, 10, 6, 12, 36)),
        isTrue,
      );
      expect(
        isSignedUrlExpired(v4, now: DateTime.utc(2026, 10, 6, 14)),
        isTrue,
      );
    });

    test('local-time now is compared in UTC', () {
      final local = DateTime.utc(2026, 10, 6, 11, 40).toLocal();
      expect(isSignedUrlExpired(v4, now: local), isFalse);
    });

    test('unsigned URL never counts as expired', () {
      expect(
        isSignedUrlExpired(
          'https://cdn.example.com/a.png',
          now: DateTime.utc(2100),
        ),
        isFalse,
      );
    });
  });

  group('imageCacheKey', () {
    const npcA =
        'https://storage.googleapis.com/example-bucket/storage/npc/Binky.png'
        '?X-Goog-Date=20261006T113640Z&X-Goog-Expires=3600&X-Goog-Signature=aaa';
    const npcB =
        'https://storage.googleapis.com/example-bucket/storage/npc/Binky.png'
        '?X-Goog-Date=20261006T120000Z&X-Goog-Expires=3600&X-Goog-Signature=bbb';
    const userA =
        'https://storage.googleapis.com/example-bucket/storage/avatars/u1/avatar_update.png'
        '?X-Goog-Signature=aaa';
    const userB =
        'https://storage.googleapis.com/example-bucket/storage/avatars/u1/avatar_update.png'
        '?X-Goog-Signature=bbb';

    test('re-signed NPC art shares one key', () {
      expect(imageCacheKey(npcA), imageCacheKey(npcB));
      expect(imageCacheKey(npcA), isNot(contains('Signature')));
    });

    test('user avatars keep the full URL (picture changes under one path)', () {
      expect(imageCacheKey(userA), userA);
      expect(imageCacheKey(userA), isNot(imageCacheKey(userB)));
    });

    test('unsigned NPC URL keys on itself', () {
      const plain = 'https://cdn.example.com/storage/npc/x.png';
      expect(imageCacheKey(plain), plain);
    });

    test('byte cache: re-signed NPC link is a hit, user avatar is not', () {
      RemoteNetworkImage.clearCache();
      final bytes = Uint8List.fromList([1, 2, 3]);
      RemoteNetworkImage.primeCache(npcA, bytes);
      RemoteNetworkImage.primeCache(userA, bytes);
      expect(RemoteNetworkImage.cachedBytes(npcB), bytes);
      expect(RemoteNetworkImage.cachedBytes(userB), isNull);
      RemoteNetworkImage.clearCache();
    });
  });
}
