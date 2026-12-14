/// Whether a thinking pause + resume should seal the current utterance
/// and start a new turn (hybrid Soniox segment / on-device Whisper clip).
abstract final class PauseResumeTurnSplit {
  PauseResumeTurnSplit._();

  /// Split on resume when pause ≥ floor (or shorter when the trailing window is
  /// saturated). Never split during wake-hold, empty clips, hybrid manual EOT
  /// (cannot `commit_turn`), or when already holding clip A (fullOnDevice).
  static bool shouldSplitOnResume({
    required int pauseMs,
    required int splitPauseMs,
    required bool wakeHoldOpen,
    required bool hasUtterance,
    bool windowSaturated = false,
    int windowFullSplitMs = 800,
    bool clientOwnsHybridManualEot = false,
    bool alreadyHoldingClipA = false,
  }) {
    if (clientOwnsHybridManualEot) {
      return false;
    }
    if (alreadyHoldingClipA) {
      return false;
    }
    if (wakeHoldOpen) {
      return false;
    }
    if (!hasUtterance) {
      return false;
    }
    if (windowSaturated && windowFullSplitMs > 0) {
      return pauseMs >= windowFullSplitMs;
    }
    if (splitPauseMs < 1) {
      return false;
    }
    return pauseMs >= splitPauseMs;
  }

  /// Where the pause is measured from.
  ///
  /// [pauseStartedAt] is the first frame under `vadNegThreshold` (0.2) of the
  /// current silence run — it is nulled by *any* frame at or above 0.2, so
  /// breath, room noise, or TTS tail at 0.25 keeps restarting it while the
  /// user's real last word sits seconds back. [lastStrongSpeechAt] is the last
  /// frame at or above `smartTurnWallClockSpeechProb` (0.5) — the truthful end
  /// of speech. Prefer it, but only once this turn has proven strong speech
  /// ([voicedMs] > 0): after a split the mark is carried into clip B while
  /// `voicedMs` resets, and anchoring on it there would re-split at once.
  static DateTime pauseAnchor({
    required DateTime pauseStartedAt,
    required DateTime? lastStrongSpeechAt,
    required int voicedMs,
  }) {
    if (voicedMs <= 0 || lastStrongSpeechAt == null) {
      return pauseStartedAt;
    }
    if (lastStrongSpeechAt.isAfter(pauseStartedAt)) {
      return pauseStartedAt;
    }
    return lastStrongSpeechAt;
  }

  /// Full on-device: clip A is sealed and its Whisper text is held; may clip B
  /// commit now without waiting for a Smart Turn verdict it cannot get
  /// (`voicedMs` is 0 after the split, so the policy never probes)?
  ///
  /// Two ways in. Clip B untouched by any voice at the soft threshold — the
  /// user simply stopped — commits at once. Clip B that saw sub-strong voice
  /// (0.2–0.5: noise, breath, or a quiet talker) must first go quiet again for
  /// [quietFrames]; a strong frame would have made `voicedMs` > 0 and handed
  /// the turn back to Smart Turn, so this never fires over real speech.
  static bool shouldCommitHeldClipEarly({
    required bool holdingClipA,
    required int voicedMs,
    required bool sawAnyVoiceSinceReset,
    required int silenceFrames,
    required int quietFrames,
  }) {
    if (!holdingClipA || voicedMs > 0) {
      return false;
    }
    if (!sawAnyVoiceSinceReset) {
      return true;
    }
    return quietFrames > 0 && silenceFrames >= quietFrames;
  }

  /// Join clip A (held) with clip B when the user is actually done.
  static String joinHeldUtterance(String held, String next) {
    var a = held.trim();
    final b = next.trim();
    if (a.isEmpty) {
      return b;
    }
    if (b.isEmpty) {
      return a;
    }
    // Whisper closes every clip with a full stop; the held clip was only
    // half a sentence ("I'm talking about." + "From" must not read as two).
    // A single dot only — "..." and "?" / "!" are the speaker's own.
    if (a.endsWith('.') && !a.endsWith('..')) {
      a = a.substring(0, a.length - 1).trimRight();
    }
    if (b.toLowerCase().startsWith(a.toLowerCase())) {
      return b;
    }
    return '$a $b';
  }
}
