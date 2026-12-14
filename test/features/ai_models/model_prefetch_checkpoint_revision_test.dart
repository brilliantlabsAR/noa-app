import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';

const _old = 'b8c25f0ac5949a5f28a0c9d55d052477f11df567';
const _new = 'a7b31970466b3afed4ef3e40645f11c315dfd939';

void main() {
  bool valid({required bool flag, String? cachedFor, String pinned = _new}) =>
      ModelPrefetchCheckpoint.diskFlagValid(
        flag: flag,
        cachedFor: cachedFor,
        pinned: pinned,
      );

  test('a flag set for the current pin is valid', () {
    expect(valid(flag: true, cachedFor: _new), isTrue);
  });

  test('a flag set for an older pin is not — only that model resets', () {
    expect(valid(flag: true, cachedFor: _old), isFalse);
  });

  test('a flag from before per-model revisions stays valid (no churn)', () {
    expect(valid(flag: true, cachedFor: null), isTrue);
  });

  test('no flag is never valid', () {
    expect(valid(flag: false, cachedFor: _new), isFalse);
    expect(valid(flag: false, cachedFor: null), isFalse);
  });
}
