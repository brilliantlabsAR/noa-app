import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';

void main() {
  // Memory only: prime / cachedBytes never touch the disk cache.
  const mb = 1024 * 1024;

  Uint8List bytes(int length) => Uint8List(length)..[0] = 1;

  test('keeps a primed picture in memory', () {
    NoaAvatarCache.prime('keep@1', bytes(10));
    expect(NoaAvatarCache.cachedBytes('keep@1'), isNotNull);
  });

  test('over the byte budget, the least recently used goes first', () {
    // 5 × 8 MB is over the 32 MB budget.
    for (var i = 0; i < 5; i++) {
      NoaAvatarCache.prime('big$i@1', bytes(8 * mb));
    }
    expect(NoaAvatarCache.cachedBytes('big0@1'), isNull);
    expect(NoaAvatarCache.cachedBytes('big4@1'), isNotNull);
  });

  test('a recently read picture outlives older ones', () {
    for (var i = 0; i < 4; i++) {
      NoaAvatarCache.prime('lru$i@1', bytes(8 * mb));
    }
    // Reading lru0 makes lru1 the oldest.
    expect(NoaAvatarCache.cachedBytes('lru0@1'), isNotNull);
    NoaAvatarCache.prime('lru4@1', bytes(8 * mb));
    expect(NoaAvatarCache.cachedBytes('lru0@1'), isNotNull);
    expect(NoaAvatarCache.cachedBytes('lru1@1'), isNull);
  });

  test('a single file over the per-file limit stays out of memory', () {
    NoaAvatarCache.prime('small@1', bytes(10));
    NoaAvatarCache.prime('huge@1', bytes(9 * mb));
    expect(NoaAvatarCache.cachedBytes('huge@1'), isNull);
    // ...and does not push anything else out.
    expect(NoaAvatarCache.cachedBytes('small@1'), isNotNull);
  });

  test('replacing a key does not count its old bytes twice', () {
    for (var i = 0; i < 8; i++) {
      NoaAvatarCache.prime('same@1', bytes(8 * mb));
    }
    NoaAvatarCache.prime('other@1', bytes(8 * mb));
    expect(NoaAvatarCache.cachedBytes('same@1'), isNotNull);
    expect(NoaAvatarCache.cachedBytes('other@1'), isNotNull);
  });

  test('many small map faces fit', () {
    for (var i = 0; i < 300; i++) {
      NoaAvatarCache.prime('face$i@1', bytes(20 * 1024));
    }
    expect(NoaAvatarCache.cachedBytes('face0@1'), isNotNull);
    expect(NoaAvatarCache.cachedBytes('face299@1'), isNotNull);
  });
}
