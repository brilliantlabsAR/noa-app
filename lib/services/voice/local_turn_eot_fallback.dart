/// DNN-independent EOT fallbacks for hybrid + fullOnDevice Smart Turn hangs.
abstract final class LocalTurnEotFallback {
  LocalTurnEotFallback._();

  /// Hybrid: Soniox text stopped growing. [transcriptChars] alone can prove
  /// speech — quiet Halo often never hits hard [vadThreshold] voicedMs.
  static bool shouldCommitTranscriptStale({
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
    if (lastTranscriptChangeAt == null) {
      return false;
    }
    if (transcriptChars < minChars) {
      return false;
    }
    if (bufferMs < minBufferMs) {
      return false;
    }
    final elapsed = now.difference(lastTranscriptChangeAt).inMilliseconds;
    return elapsed >= staleMs;
  }

  /// Hard ceiling; prefer silence/stale first so long speech is allowed.
  static bool shouldCommitMaxUtterance({
    required DateTime? turnOpenedAt,
    required DateTime now,
    required int maxUtteranceMs,
    required int bufferMs,
    required int minBufferMs,
  }) {
    if (turnOpenedAt == null) {
      return false;
    }
    if (bufferMs < minBufferMs) {
      return false;
    }
    return now.difference(turnOpenedAt).inMilliseconds >= maxUtteranceMs;
  }
}
