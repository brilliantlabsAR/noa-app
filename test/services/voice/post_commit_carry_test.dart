import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/post_commit_carry.dart';

List<double> _ramp(int start, int count) =>
    List<double>.generate(count, (i) => (start + i).toDouble());

void main() {
  test('ignores audio until started', () {
    final carry = PostCommitCarry(preRollSamples: 0);
    carry.add(_ramp(0, 100));
    carry.markVoiced();
    expect(carry.isActive, isFalse);
    expect(carry.takeOlderThan(0), isEmpty);
  });

  test('silence-only carry is never prepended', () {
    final carry = PostCommitCarry(preRollSamples: 0)..start();
    carry.add(_ramp(0, 5000));
    expect(carry.takeOlderThan(1000), isEmpty);
    expect(carry.isActive, isFalse);
  });

  test('returns voiced audio older than the recent ring, no overlap', () {
    final carry = PostCommitCarry(preRollSamples: 100)..start();
    carry.add(_ramp(0, 1000)); // silence
    carry.markVoiced(); // first voice lands at sample 1000 → keep from 900
    carry.add(_ramp(1000, 3000));
    // Ring already holds the newest 2000 samples (2000..3999).
    final out = carry.takeOlderThan(2000);
    expect(out.first, 900);
    expect(out.last, 1999);
    expect(out.length, 1100);
    expect(carry.isActive, isFalse);
  });

  test('empty when the recent ring already covers the voice', () {
    final carry = PostCommitCarry(preRollSamples: 0)..start();
    carry.add(_ramp(0, 3000));
    carry.markVoiced();
    carry.add(_ramp(3000, 500));
    expect(carry.takeOlderThan(2000), isEmpty);
  });

  test('cap trims oldest audio and keeps the voice index aligned', () {
    final carry = PostCommitCarry(maxSamples: 1000, preRollSamples: 0)..start();
    carry.add(_ramp(0, 600));
    carry.markVoiced(); // voice at 600
    carry.add(_ramp(600, 800)); // 1400 total → trim 400, voice now index 200
    expect(carry.length, 1000);
    final out = carry.takeOlderThan(100);
    expect(out.first, 600);
    expect(out.last, 1299);
  });

  test('stale voice is dropped', () {
    final carry = PostCommitCarry(
      maxSamples: 100000,
      maxAgeSamples: 1000,
      preRollSamples: 0,
    )..start();
    carry.add(_ramp(0, 500));
    carry.markVoiced();
    carry.add(_ramp(500, 2000)); // 2000 samples since last voice > 1000
    expect(carry.takeOlderThan(100), isEmpty);
  });

  test('later voice refreshes staleness', () {
    final carry = PostCommitCarry(
      maxSamples: 100000,
      maxAgeSamples: 1000,
      preRollSamples: 0,
    )..start();
    carry.add(_ramp(0, 500));
    carry.markVoiced();
    carry.add(_ramp(500, 2000));
    carry.markVoiced();
    carry.add(_ramp(2500, 200));
    final out = carry.takeOlderThan(100);
    expect(out.first, 500);
    expect(out.last, 2599);
  });

  test('wall-clock age drops voice across a gap with no samples fed', () {
    var t = DateTime(2026, 9, 15, 12);
    final carry = PostCommitCarry(preRollSamples: 0, now: () => t)..start();
    carry.add(_ramp(0, 100));
    carry.markVoiced();
    carry.add(_ramp(100, 500));
    // VAS inactive for 11 s: sample age never advanced.
    t = t.add(const Duration(seconds: 11));
    expect(carry.takeOlderThan(10), isEmpty);
  });

  test('wall-clock age keeps fresh voice', () {
    var t = DateTime(2026, 9, 15, 12);
    final carry = PostCommitCarry(preRollSamples: 0, now: () => t)..start();
    carry.add(_ramp(0, 100));
    carry.markVoiced();
    carry.add(_ramp(100, 500));
    t = t.add(const Duration(seconds: 9));
    expect(carry.takeOlderThan(10), _ramp(100, 490));
  });

  test('ring wraps many times and still returns contiguous audio', () {
    final carry = PostCommitCarry(maxSamples: 10, preRollSamples: 0)..start();
    carry.markVoiced(); // voice at the very start; trimmed along with the ring
    for (var s = 0; s < 50; s += 3) {
      carry.add(_ramp(s, 3)); // 51 samples in chunks of 3, wraps 5 times
    }
    expect(carry.length, 10);
    // Held: 41..50. Ring already holds the newest 2 → carry 41..48.
    expect(carry.takeOlderThan(2), _ramp(41, 8));
  });

  group('freeze', () {
    test('keeps voiced audio up to agent start and stops collecting', () {
      final carry = PostCommitCarry(preRollSamples: 100)..start();
      carry.add(_ramp(0, 1000));
      carry.markVoiced(); // keep from 900
      carry.add(_ramp(1000, 1000));
      carry.freeze();
      expect(carry.isActive, isFalse);
      expect(carry.isFrozen, isTrue);
      carry.add(_ramp(2000, 3000)); // agent bleed + barge: counted, not stored
      carry.markVoiced(); // ignored while frozen
      expect(carry.length, 2000);
      // Seed = newest 3000 samples (2000..4999): no overlap with frozen audio.
      final out = carry.takeFrozenVoiced(3000);
      expect(out, _ramp(900, 1100));
      expect(carry.isFrozen, isFalse);
      expect(carry.isActive, isFalse);
    });

    test('trims the tail a long seed already covers', () {
      final carry = PostCommitCarry(preRollSamples: 0)..start();
      carry.markVoiced();
      carry.add(_ramp(0, 1000));
      carry.freeze();
      carry.add(_ramp(1000, 200));
      // Seed = newest 500 (700..1199) → frozen keeps 0..699.
      expect(carry.takeFrozenVoiced(500), _ramp(0, 700));
    });

    test('silence-only carry is dropped on freeze', () {
      final carry = PostCommitCarry(preRollSamples: 0)..start();
      carry.add(_ramp(0, 1000));
      carry.freeze();
      expect(carry.isFrozen, isFalse);
      expect(carry.takeFrozenVoiced(0), isEmpty);
    });

    test('freeze is a no-op when not collecting', () {
      final carry = PostCommitCarry(preRollSamples: 0);
      carry.freeze();
      expect(carry.isFrozen, isFalse);
    });

    test('frozen too long by wall clock is dropped', () {
      var t = DateTime(2026, 9, 15, 12);
      final carry = PostCommitCarry(preRollSamples: 0, now: () => t)..start();
      carry.markVoiced();
      carry.add(_ramp(0, 500));
      carry.freeze();
      t = t.add(const Duration(seconds: 7));
      expect(carry.takeFrozenVoiced(0), isEmpty);
      expect(carry.isFrozen, isFalse);
    });

    test('frozen too long by samples is dropped', () {
      final carry = PostCommitCarry(
        preRollSamples: 0,
        maxFrozenAgeSamples: 1000,
      )..start();
      carry.markVoiced();
      carry.add(_ramp(0, 500));
      carry.freeze();
      carry.add(_ramp(500, 1500));
      expect(carry.takeFrozenVoiced(0), isEmpty);
    });

    test('stale voice inside a fresh freeze is dropped', () {
      var t = DateTime(2026, 9, 15, 12);
      final carry = PostCommitCarry(preRollSamples: 0, now: () => t)..start();
      carry.markVoiced();
      carry.add(_ramp(0, 500));
      t = t.add(const Duration(seconds: 8));
      carry.freeze();
      t = t.add(const Duration(seconds: 3)); // voice 11 s old, frozen 3 s
      expect(carry.takeFrozenVoiced(0), isEmpty);
    });

    test('takeOlderThan never returns frozen audio and clears it', () {
      final carry = PostCommitCarry(preRollSamples: 0)..start();
      carry.markVoiced();
      carry.add(_ramp(0, 500));
      carry.freeze();
      expect(carry.takeOlderThan(0), isEmpty);
      expect(carry.isFrozen, isFalse);
      expect(carry.takeFrozenVoiced(0), isEmpty);
    });

    test('start and clear drop a frozen carry', () {
      final carry = PostCommitCarry(maxSamples: 10, preRollSamples: 0)..start();
      carry.markVoiced();
      carry.add(_ramp(100, 10));
      carry.freeze();
      carry.start();
      expect(carry.isFrozen, isFalse);
      expect(carry.isActive, isTrue);
      carry.add(_ramp(0, 5));
      expect(carry.length, 5);
      expect(carry.takeFrozenVoiced(0), isEmpty); // not frozen
      carry.start();
      carry.markVoiced();
      carry.add(_ramp(0, 5));
      carry.freeze();
      carry.clear();
      expect(carry.isFrozen, isFalse);
      expect(carry.takeFrozenVoiced(0), isEmpty);
    });

    test('ring wrap before freeze returns contiguous audio', () {
      final carry = PostCommitCarry(maxSamples: 10, preRollSamples: 0)..start();
      carry.markVoiced();
      for (var s = 0; s < 50; s += 3) {
        carry.add(_ramp(s, 3)); // 51 samples, wraps; held 41..50
      }
      carry.freeze();
      carry.add(_ramp(51, 4));
      expect(carry.takeFrozenVoiced(4), _ramp(41, 10));
    });
  });

  test('restart reuses the ring without leaking old audio', () {
    final carry = PostCommitCarry(maxSamples: 10, preRollSamples: 0)..start();
    carry.add(_ramp(100, 10));
    carry.clear();
    carry.start();
    carry.markVoiced();
    carry.add(_ramp(0, 6));
    expect(carry.length, 6);
    expect(carry.takeOlderThan(1), _ramp(0, 5));
  });
}
