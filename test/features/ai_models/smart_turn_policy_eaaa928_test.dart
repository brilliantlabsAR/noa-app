import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';

/// TheStage AppleSDK eaaa928 policy changes, ported from
/// `examples/voice_assistant/test/smart_turn_policy_test.dart`. Each test sets
/// the knob under test explicitly so the SDK frame counts hold.
class _Harness {
  _Harness({SmartTurnConfig? config, this.probeResult = 0.0}) {
    _config = config ?? _sdk();
    policy = SmartTurnPolicy(
      probe: _probe,
      windowProvider: () => window,
      config: () => _config,
    );
    policy.onCommit = () {
      commits++;
    };
  }

  late SmartTurnPolicy policy;
  late SmartTurnConfig _config;

  double probeResult;
  int commits = 0;
  int probeCalls = 0;
  List<double> window = List<double>.filled(16000, 0.1);
  Completer<double>? gate;

  Future<double> _probe(List<double> w) {
    probeCalls++;
    if (gate != null) {
      return gate!.future;
    }
    return Future.value(probeResult);
  }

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

/// Knobs under test set explicitly; everything else is the shipping default.
SmartTurnConfig _sdk({
  int probeTimeoutMs = 0,
  int onsetFrames = 1,
  double adaptiveFloorP = 0,
}) {
  return SmartTurnConfig(
    probeTimeoutMs: probeTimeoutMs,
    onsetFrames: onsetFrames,
    adaptiveFloorP: adaptiveFloorP,
  );
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  // 32 ms frames: pause trigger 8 frames, re-eval 4, floor 2000 ms = 63.

  group('config', () {
    test('full on-device defaults carry the SDK knobs', () {
      const cfg = SmartTurnConfig();
      expect(cfg.probeTimeoutMs, PipelineConfig.smartTurnProbeTimeoutMs);
      expect(cfg.onsetFrames, 2);
      expect(cfg.adaptiveFloorP, 0.15);
      expect(cfg.adaptiveFloorMs, 1000);
    });

    test('one profile: no hybrid-only uplink guards', () {
      const cfg = SmartTurnConfig();
      expect(cfg.maxSilenceMs, PipelineConfig.smartTurnMaxSilenceMs);
      expect(cfg.eotHighConfidence, 1.0);
    });
  });

  group('A2 probe timeout + queued checkpoint', () {
    test(
      'a checkpoint during an in-flight probe is queued, not dropped',
      () async {
        final h = _Harness();
        h.gate = Completer<double>();
        await h.feed(8);
        expect(h.probeCalls, 1);
        await h.feed(4);
        expect(h.probeCalls, 1, reason: 'single-flight still holds');
        final gate = h.gate!;
        h.gate = null;
        h.probeResult = 0.1;
        gate.complete(0.1);
        await _flush();
        expect(h.probeCalls, 2, reason: 'queued checkpoint launched on return');
      },
    );

    test('a slow probe yields no verdict and frees the slot', () async {
      final h = _Harness(config: _sdk(probeTimeoutMs: 20), probeResult: 0.99);
      h.gate = Completer<double>();
      await h.feed(8);
      expect(h.probeCalls, 1);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(h.policy.probeTimeouts, 1);
      h.gate = null;
      await h.feed(4);
      expect(h.probeCalls, 2);
      expect(h.commits, 0, reason: 'timed-out probe contributed nothing');
      await h.feed(4);
      expect(h.commits, 1);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonVerdict);
    });

    test('a late result from a timed-out probe is discarded', () async {
      final h = _Harness(config: _sdk(probeTimeoutMs: 20));
      h.gate = Completer<double>();
      await h.feed(8);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      final late = h.gate!;
      h.gate = null;
      h.probeResult = 0.0;
      late.complete(0.99);
      await _flush();
      await h.feed(4);
      expect(h.commits, 0);
    });
  });

  group('C1 onset debounce', () {
    test('onsetFrames 2: one voiced frame does not reset the run', () async {
      final h = _Harness(config: _sdk(onsetFrames: 2), probeResult: 0.99);
      await h.feed(8);
      await h.feed(1, voiced: true);
      await h.feed(3);
      expect(h.commits, 1, reason: 'spike ignored, second positive commits');
    });

    test('onsetFrames 2: two voiced frames reset the run', () async {
      final h = _Harness(config: _sdk(onsetFrames: 2), probeResult: 0.99);
      await h.feed(8);
      await h.feed(2, voiced: true);
      await h.feed(8);
      expect(h.commits, 0);
      await h.feed(4);
      expect(h.commits, 1);
    });

    test('onsetFrames 1 keeps the classic single-frame reset', () async {
      final h = _Harness(probeResult: 0.99);
      await h.feed(8);
      await h.feed(1, voiced: true);
      await h.feed(8);
      expect(h.commits, 0);
    });
  });

  group('B3 adaptive floor', () {
    test('a "maybe" verdict shrinks the floor to adaptiveFloorMs', () async {
      final h = _Harness(config: _sdk(adaptiveFloorP: 0.5), probeResult: 0.6);
      // 1000 ms / 32 ms frames, rounded = 31.
      await h.feed(30);
      expect(h.commits, 0);
      await h.feed(1);
      expect(h.commits, 1);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonAdaptiveFloor);
    });

    test('verdicts below adaptiveFloorP keep the full floor', () async {
      final h = _Harness(config: _sdk(adaptiveFloorP: 0.5), probeResult: 0.2);
      await h.feed(62);
      expect(h.commits, 0);
      await h.feed(1);
      expect(h.commits, 1);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonFloor);
    });

    test('a later "not finished" verdict restores the full floor', () async {
      // Field 2026-09-23: 0.64 then 0.03 must not cut at 1.2 s.
      final h = _Harness(config: _sdk(adaptiveFloorP: 0.5), probeResult: 0.6);
      await h.feed(12);
      h.probeResult = 0.03;
      await h.feed(30);
      expect(h.commits, 0);
      await h.feed(21);
      expect(h.commits, 1);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonFloor);
    });

    test('resumed speech forgets the maybe verdict', () async {
      final h = _Harness(config: _sdk(adaptiveFloorP: 0.5), probeResult: 0.6);
      await h.feed(12);
      await h.feed(1, voiced: true);
      h.probeResult = 0.2;
      await h.feed(40);
      expect(h.commits, 0);
    });
  });

  group('B4 lexical hold', () {
    test('suppresses probes and commits on its own floor', () async {
      final h = _Harness(probeResult: 0.99);
      await h.feed(12);
      expect(h.commits, 1);
      final probesBefore = h.probeCalls;
      h.policy.armLexicalHold(floorMs: 1200);
      expect(h.policy.lexicalHoldActive, isTrue);
      expect(h.policy.committed, isFalse);
      await h.feed(37);
      expect(h.commits, 1, reason: 'not yet at the lexical floor');
      expect(h.probeCalls, probesBefore, reason: 'no probes under hold');
      await h.feed(1);
      expect(h.commits, 2);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonLexicalFloor);
    });

    test(
      'resumed speech lifts the hold and the policy runs normally',
      () async {
        final h = _Harness(probeResult: 0.99);
        await h.feed(12);
        h.policy.armLexicalHold(floorMs: 1200);
        await h.feed(10);
        await h.feed(2, voiced: true);
        expect(h.policy.lexicalHoldActive, isFalse);
        await h.feed(12);
        expect(h.commits, 2);
        expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonVerdict);
      },
    );

    test('the hard floor still applies under a long lexical floor', () async {
      final h = _Harness();
      await h.feed(12);
      h.policy.armLexicalHold(floorMs: 5000);
      await h.feed(63);
      expect(h.commits, 1);
      expect(h.policy.lastCommitReason, SmartTurnPolicy.reasonFloor);
    });

    test('reset clears the hold', () async {
      final h = _Harness(probeResult: 0.99);
      await h.feed(12);
      h.policy.armLexicalHold(floorMs: 1200);
      h.policy.reset();
      expect(h.policy.lexicalHoldActive, isFalse);
    });
  });

  test('silenceMs follows the debounced run and zeroes on commit', () async {
    final h = _Harness(probeResult: 0.99);
    await h.feed(5);
    expect(h.policy.silenceMs, 5 * PipelineConfig.vadFrameMs);
    await h.feed(7);
    expect(h.commits, 1);
    expect(h.policy.silenceMs, 0);
    expect(h.policy.lastCommitSilenceMs, 12 * PipelineConfig.vadFrameMs);
  });
}
