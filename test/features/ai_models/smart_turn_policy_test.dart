import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';

class _Harness {
  _Harness({SmartTurnConfig? config, this.probeResult = 0.0}) {
    _config = config ?? const SmartTurnConfig();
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

  Future<void> feed(
    int n, {
    bool voiced = false,
    int voicedMs = 5000,
    int bufferMs = 5000,
    bool holdOpen = false,
  }) async {
    for (var i = 0; i < n; i++) {
      policy.onFrame(
        voiced: voiced,
        voicedMs: voicedMs,
        bufferMs: bufferMs,
        holdOpen: holdOpen,
      );
      await Future<void>.delayed(Duration.zero);
    }
  }
}

void main() {
  test('does not probe before the pause trigger', () async {
    final h = _Harness();
    await h.feed(7);
    expect(h.probeCalls, 0);
    expect(h.commits, 0);
  });

  test('probes exactly at the pause trigger', () async {
    final h = _Harness();
    await h.feed(8);
    expect(h.probeCalls, 1);
  });

  test('one sure verdict does not commit; the second positive does', () async {
    // AppleSDK style: no single-verdict bypass on full on-device.
    final h = _Harness(probeResult: 0.99);
    await h.feed(11);
    expect(h.probeCalls, 1);
    expect(h.commits, 0);
    // Second probe at 12 frames × 32ms = 384ms.
    await h.feed(1);
    expect(h.commits, 1);
  });

  test(
    'threshold verdicts commit on the confirm streak, no breath floor',
    () async {
      final h = _Harness(probeResult: 0.95);
      await h.feed(11);
      expect(h.commits, 0);
      // Second positive at 12 frames × 32ms = 384ms.
      await h.feed(1);
      expect(h.commits, 1);
    },
  );

  test('hard silence floor commits even when the model says no', () async {
    final h = _Harness(probeResult: 0.0);
    // 2000 ms / 32 ms frame = 63 frames.
    await h.feed(62);
    expect(h.commits, 0);
    await h.feed(1);
    expect(h.commits, 1);
  });

  test('does not probe below minSpeechMs of voiced audio', () async {
    final h = _Harness(probeResult: 0.99);
    await h.feed(20, voicedMs: 100);
    expect(h.probeCalls, 0);
    expect(h.commits, 0);
  });

  test('does not probe below the 1 s buffer guard', () async {
    final h = _Harness(probeResult: 0.99);
    await h.feed(20, bufferMs: 500);
    expect(h.probeCalls, 0);
    expect(h.commits, 0);
  });

  test('holdOpen suppresses commit and resets the silence run', () async {
    final h = _Harness(probeResult: 0.99);
    await h.feed(70, holdOpen: true);
    expect(h.commits, 0);
    expect(h.probeCalls, 0);
  });

  test('infer error does not commit', () async {
    final h = _Harness();
    h.gate = Completer<double>();
    await h.feed(8);
    expect(h.probeCalls, 1);
    h.gate!.completeError(StateError('infer failed'));
    h.gate = null;
    await Future<void>.delayed(Duration.zero);
    expect(h.commits, 0);
  });

  test('saturated 1.0 verdict does not bypass confirmCount when '
      'eotHighConfidence is 1.0 (bypass disabled)', () async {
    // int8 classifier + fp16 sigmoid can saturate to exactly 1.0. With the
    // "1.0 disables the bypass" contract that must still need the streak.
    // Re-eval every 10 frames (320 ms) so the second probe lands well before
    // maxSilence.
    SmartTurnConfig cfg(double highConfidence) => SmartTurnConfig(
      eotHighConfidence: highConfidence,
      eotConfirmCount: 2,
      reevalIntervalMs: 320,
    );

    // Control: a bypass below 1.0 does commit on the first saturated probe,
    // proving this path is live.
    final enabled = _Harness(probeResult: 1.0, config: cfg(0.999));
    await enabled.feed(8);
    expect(enabled.probeCalls, 1);
    expect(enabled.commits, 1);

    final h = _Harness(probeResult: 1.0, config: cfg(1.0));
    await h.feed(8);
    expect(h.probeCalls, 1);
    // Silence floor is off, so only the missing confirmation holds it.
    await h.feed(9);
    expect(h.probeCalls, 1);
    expect(h.commits, 0, reason: 'saturated 1.0 must not commit on one probe');
    // Pause trigger + 10 frames: second probe confirms the streak.
    await h.feed(1);
    expect(h.probeCalls, 2);
    expect(h.commits, 1, reason: 'commits on the second confirmation');
  });

  test(
    'short buffer never probes but still seals at the silence floor',
    () async {
      // Hybrid and full share one profile: no commit-buffer guard, no 5 s
      // ceiling. A thin clip must still COMMIT at the 2 s floor (never-hang).
      final h = _Harness(probeResult: 0.99);
      await h.feed(62, bufferMs: 400);
      expect(h.probeCalls, 0);
      expect(h.commits, 0);
      await h.feed(1, bufferMs: 400);
      expect(h.commits, 1);
    },
  );
}
