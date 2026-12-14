/// Pure helpers for end-of-TTS echo protection (tail-catch mitigation).
library;

/// Whether AC-RMS interruption zeroing should apply for this frame.
///
/// True while the agent is speaking (realtime barge-in), during the
/// post-response deaf window, or during the post-deaf RMS hangover.
bool shouldApplyInterruptionRmsGate({
  required bool realtimeInterruptActive,
  required int postResponseDeafFrames,
  required DateTime? hangoverUntil,
  DateTime? now,
}) {
  if (realtimeInterruptActive) {
    return true;
  }
  if (postResponseDeafFrames > 0) {
    return true;
  }
  final until = hangoverUntil;
  if (until != null && (now ?? DateTime.now()).isBefore(until)) {
    return true;
  }
  return false;
}
