import 'package:noa/services/voice/local_turn_eot_fallback.dart';

export 'package:noa/services/voice/local_turn_eot_fallback.dart'
    show LocalTurnEotFallback;

/// Compatibility wrappers for call sites that still use the hybrid-named API.
abstract final class HybridTranscriptStaleEot {
  HybridTranscriptStaleEot._();

  static bool shouldCommit({
    required DateTime? lastTranscriptChangeAt,
    required int transcriptChars,
    required DateTime now,
    required int staleMs,
    required int minChars,
    required int voicedMs,
    required int minVoicedMs,
    required int bufferMs,
    required int minBufferMs,
  }) {
    return LocalTurnEotFallback.shouldCommitTranscriptStale(
      lastTranscriptChangeAt: lastTranscriptChangeAt,
      transcriptChars: transcriptChars,
      now: now,
      staleMs: staleMs,
      minChars: minChars,
      voicedMs: voicedMs,
      minVoicedMs: minVoicedMs,
      bufferMs: bufferMs,
      minBufferMs: minBufferMs,
    );
  }

  static bool shouldCommitMaxUtterance({
    required DateTime? turnOpenedAt,
    required DateTime now,
    required int maxUtteranceMs,
    required int bufferMs,
    required int minBufferMs,
  }) {
    return LocalTurnEotFallback.shouldCommitMaxUtterance(
      turnOpenedAt: turnOpenedAt,
      now: now,
      maxUtteranceMs: maxUtteranceMs,
      bufferMs: bufferMs,
      minBufferMs: minBufferMs,
    );
  }
}
