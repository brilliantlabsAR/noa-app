import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/hybrid_transcript_stale_eot.dart';

void main() {
  final now = DateTime.utc(2026, 9, 3, 2, 51, 56);

  group('shouldCommit', () {
    test('false when no transcript yet', () {
      expect(
        HybridTranscriptStaleEot.shouldCommit(
          lastTranscriptChangeAt: null,
          transcriptChars: 40,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 5000,
          minVoicedMs: 500,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isFalse,
      );
    });

    test('false while STT is still growing', () {
      expect(
        HybridTranscriptStaleEot.shouldCommit(
          lastTranscriptChangeAt: now.subtract(
            const Duration(milliseconds: 500),
          ),
          transcriptChars: 40,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 5000,
          minVoicedMs: 500,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isFalse,
      );
    });

    test('true after stale window with enough PCM and text', () {
      expect(
        HybridTranscriptStaleEot.shouldCommit(
          lastTranscriptChangeAt: now.subtract(
            const Duration(milliseconds: 2800),
          ),
          transcriptChars: 40,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 5000,
          minVoicedMs: 500,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isTrue,
      );
    });

    test('false when text too short', () {
      expect(
        HybridTranscriptStaleEot.shouldCommit(
          lastTranscriptChangeAt: now.subtract(const Duration(seconds: 5)),
          transcriptChars: 3,
          now: now,
          staleMs: 2800,
          minChars: 8,
          voicedMs: 5000,
          minVoicedMs: 500,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isFalse,
      );
    });
  });

  group('shouldCommitMaxUtterance', () {
    test('true after max wall clock', () {
      expect(
        HybridTranscriptStaleEot.shouldCommitMaxUtterance(
          turnOpenedAt: now.subtract(const Duration(seconds: 45)),
          now: now,
          maxUtteranceMs: 45000,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isTrue,
      );
    });

    test('false before max wall clock', () {
      expect(
        HybridTranscriptStaleEot.shouldCommitMaxUtterance(
          turnOpenedAt: now.subtract(const Duration(seconds: 20)),
          now: now,
          maxUtteranceMs: 45000,
          bufferMs: 5000,
          minBufferMs: 2800,
        ),
        isFalse,
      );
    });
  });
}
