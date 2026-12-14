import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart';

/// EOT is stamped once the smart-turn ladder has already run, so a box anchored
/// on it silently omits 650–1300 ms of every turn. These lock in the split.
void main() {
  final t0 = DateTime(2026, 9, 11, 16, 0, 0);

  VoiceTurnLatencyRecord turn({DateTime? lastVoicedAt}) {
    return VoiceTurnLatencyRecord(
      turnIndex: 10,
      startedAt: t0,
      mode: VoiceSessionMode.fullOnDevice,
      device: 'Halo',
      route: 'bluetooth',
      userSpeechStartAt: t0,
      lastVoicedAt: lastVoicedAt,
      userSpeechEndEotAt: t0.add(const Duration(milliseconds: 3500)),
      eotReason: 'smart-turn',
      sttInferStartAt: t0.add(const Duration(milliseconds: 3500)),
      sttInferEndAt: t0.add(const Duration(milliseconds: 3561)),
      sttAudioSamples: 45120,
      agentFirstTokenAt: t0.add(const Duration(milliseconds: 7661)),
      ttsFirstChunkAt: t0.add(const Duration(milliseconds: 8124)),
      hardwarePlayoutStartAt: t0.add(const Duration(milliseconds: 8124)),
    );
  }

  group('EOT ladder accounting', () {
    test('ladder is last voiced frame to COMMIT, not the dispatch gap', () {
      final r = turn(lastVoicedAt: t0.add(const Duration(milliseconds: 2820)));

      expect(r.eotLadderMs, 680, reason: '3500 - 2820');
      expect(
        r.eotToSttDispatchMs,
        0,
        reason: 'COMMIT and Whisper start are back to back',
      );
    });

    test('true latency exceeds turnaround by exactly the ladder', () {
      final r = turn(lastVoicedAt: t0.add(const Duration(milliseconds: 2820)));

      expect(r.turnaroundLatencyMs, 4624, reason: '8124 - 3500');
      expect(r.trueTurnaroundMs, 5304, reason: '8124 - 2820');
      expect(r.trueTurnaroundMs! - r.turnaroundLatencyMs!, r.eotLadderMs);
    });

    test('degrades to null rather than lying when last-voiced is missing', () {
      final r = turn();

      expect(r.eotLadderMs, isNull);
      expect(r.trueTurnaroundMs, isNull);
      expect(r.turnaroundLatencyMs, isNotNull);
    });

    test('utterance duration stops at the last word, not at COMMIT', () {
      final r = turn(lastVoicedAt: t0.add(const Duration(milliseconds: 2820)));
      expect(r.userSpeechDurationMs, 2820);
    });

    test('box labels the ladder and the true latency', () {
      final box = turn(lastVoicedAt: t0.add(const Duration(milliseconds: 2820)))
          .formatAsciiBox();

      expect(box, contains('= EOT ladder (word→COMMIT)'));
      expect(box, contains('TRUE LATENCY'));
      expect(
        box,
        isNot(contains('VAD Silence / EOT Confirm')),
        reason: 'the old label claimed to measure the silence window',
      );
      // ignore: avoid_print
      print(box);
    });
  });
}
