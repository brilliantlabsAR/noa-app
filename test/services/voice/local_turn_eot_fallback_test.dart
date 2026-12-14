import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/local_turn_eot_fallback.dart';

void main() {
  final now = DateTime.utc(2026, 9, 3, 3, 0, 0);

  group('shouldCommitTranscriptStale', () {
    test('true after stale Soniox text', () {
      expect(
        LocalTurnEotFallback.shouldCommitTranscriptStale(
          lastTranscriptChangeAt: now.subtract(
            const Duration(milliseconds: 2800),
          ),
          transcriptChars: 40,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 5000,
          minVoicedMs: 250,
          bufferMs: 5000,
          minBufferMs: 1000,
        ),
        isTrue,
      );
    });

    test('true with zero hard-VAD voicedMs when Soniox has text', () {
      expect(
        LocalTurnEotFallback.shouldCommitTranscriptStale(
          lastTranscriptChangeAt: now.subtract(
            const Duration(milliseconds: 2800),
          ),
          transcriptChars: 40,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 0,
          minVoicedMs: 250,
          bufferMs: 5000,
          minBufferMs: 1000,
        ),
        isTrue,
      );
    });
  });

  group('shouldCommitMaxUtterance', () {
    test('allows long speech under 120s ceiling', () {
      expect(
        LocalTurnEotFallback.shouldCommitMaxUtterance(
          turnOpenedAt: now.subtract(const Duration(seconds: 90)),
          now: now,
          maxUtteranceMs: 120000,
          bufferMs: 5000,
          minBufferMs: 1000,
        ),
        isFalse,
      );
    });

    test('true at hard ceiling', () {
      expect(
        LocalTurnEotFallback.shouldCommitMaxUtterance(
          turnOpenedAt: now.subtract(const Duration(seconds: 120)),
          now: now,
          maxUtteranceMs: 120000,
          bufferMs: 5000,
          minBufferMs: 1000,
        ),
        isTrue,
      );
    });
  });
}
