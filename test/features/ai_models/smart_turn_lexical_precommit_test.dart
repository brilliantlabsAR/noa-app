import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';

/// Pre-commit lexical check on [SmartTurnPolicy]: a verdict that is
/// about to commit consults [SmartTurnPolicy.lexicalCheck]; a hold keeps
/// the turn open for `lexicalFloorMs` of further silence, with no commit
/// in between.
class _Harness {
  _Harness({
    SmartTurnConfig? config,
    this.probeResult = 0.99,
    this.holdReason,
  }) {
    _config =
        config ??
        const SmartTurnConfig(
          adaptiveFloorP: 0.5,
          adaptiveFloorMs: 1200,
          lexicalFloorMs: 1200,
        );
    policy = SmartTurnPolicy(
      probe: _probe,
      windowProvider: () => List<double>.filled(16000, 0.1),
      config: () => _config,
    );
    policy.onCommit = () => commits++;
    policy.lexicalCheck = () {
      checks++;
      return holdReason;
    };
    policy.onLexicalHold = (r) => holds.add(r);
  }

  late final SmartTurnPolicy policy;
  late SmartTurnConfig _config;
  double probeResult;
  String? holdReason;
  int commits = 0;
  int checks = 0;
  final holds = <String>[];

  Future<double> _probe(List<double> w) => Future.value(probeResult);

  Future<void> feed(int n, {bool voiced = false}) async {
    for (var i = 0; i < n; i++) {
      policy.onFrame(
        voiced: voiced,
        voicedMs: 5000,
        bufferMs: 5000,
        holdOpen: false,
      );
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  // 32 ms frames: pauseTrigger 256 ms = 8 frames, re-eval 120 ms ≈ 4
  // frames, confirm count 2 → the verdict commit is due at frame 12.

  test('a release lets the verdict commit as before', () async {
    final h = _Harness();
    await h.feed(12);
    expect(h.commits, 1);
    expect(h.checks, 1, reason: 'consulted once, at the commit');
    expect(h.policy.lastCommitReason, 'verdict');
    expect(h.policy.lexicalHoldActive, isFalse);
  });

  test('a hold replaces the commit and waits lexicalFloorMs more', () async {
    final h = _Harness(holdReason: 'tail:to');
    await h.feed(12);
    expect(h.commits, 0, reason: 'no commit, the turn simply stays open');
    expect(h.holds, ['tail:to']);
    expect(h.policy.lexicalHoldActive, isTrue);
    expect(h.policy.lastLexicalHoldReason, 'tail:to');
    // The floor counts from the hold: 12 + 38 frames (1200 ms) = 50.
    await h.feed(37);
    expect(h.commits, 0, reason: 'not yet at the lexical floor');
    await h.feed(1);
    expect(h.commits, 1);
    expect(h.policy.lastCommitReason, 'lexical-floor');
  });

  test('probes stop under the hold; the check is not asked again', () async {
    final h = _Harness(holdReason: 'wh');
    await h.feed(12);
    final checks = h.checks;
    await h.feed(30);
    expect(h.checks, checks, reason: 'held once, no further checks');
    expect(h.commits, 0);
  });

  test('resumed speech lifts the hold and the policy runs normally', () async {
    final h = _Harness(holdReason: 'modal-subject');
    await h.feed(12);
    expect(h.policy.lexicalHoldActive, isTrue);
    h.holdReason = null; // the continued transcript is complete
    await h.feed(2, voiced: true);
    expect(h.policy.lexicalHoldActive, isFalse);
    await h.feed(12);
    expect(h.commits, 1);
    expect(h.policy.lastCommitReason, 'verdict');
  });

  test('the hard floor still ends a held turn', () async {
    final h = _Harness(
      config: const SmartTurnConfig(lexicalFloorMs: 5000),
      holdReason: 'filler',
    );
    await h.feed(12);
    expect(h.commits, 0);
    await h.feed(63 - 12); // maxSilenceMs 2000 = 63 frames
    expect(h.commits, 1);
    expect(h.policy.lastCommitReason, 'floor');
  });

  test('the adaptive floor consults the check too', () async {
    final h = _Harness(
      config: const SmartTurnConfig(
        adaptiveFloorP: 0.5,
        adaptiveFloorMs: 600,
        lexicalFloorMs: 1200,
      ),
      probeResult: 0.6,
      holdReason: 'desire',
    );
    await h.feed(19); // 608 ms >= adaptiveFloorMs with a 0.6 "maybe"
    expect(h.commits, 0);
    expect(h.holds, ['desire']);
    // Lexical floor: 19 + 38 = 57 frames, still under the 2000 ms floor.
    await h.feed(37);
    expect(h.commits, 0);
    await h.feed(1);
    expect(h.commits, 1);
    expect(h.policy.lastCommitReason, 'lexical-floor');
  });

  test('lexicalFloorMs 0 disables the pre-commit check', () async {
    final h = _Harness(
      config: const SmartTurnConfig(lexicalFloorMs: 0),
      holdReason: 'tail:to',
    );
    await h.feed(12);
    expect(h.commits, 1);
    expect(h.checks, 0);
  });
}
