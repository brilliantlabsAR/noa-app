class ChatConstants {
  /// Vertical gap between chat overlay bubbles (excluding tail reserve).
  static const double overlayMessageGap = 16.0;

  /// Extra space below agent bubbles so the speech tail does not overlap the next row.
  static const double overlayAgentTailReserve = 14.0;

  /// Max width fraction for agent reply bubbles in the overlay list.
  static const double overlayAgentBubbleMaxWidthFraction = 0.80;

  /// Max width fraction for the compact thinking indicator row.
  static const double overlayThinkingBubbleMaxWidthFraction = 0.55;

  /// Metadata flag — agent reply uses cinematic typewriter reveal.
  static const String cinematicRevealKey = 'cinematicReveal';

  /// Metadata flag — lk.chat stream still in progress.
  static const String agentReplyStreamingKey = 'agentReplyStreaming';

  /// Metadata flag — live user STT still in progress.
  /// Cloud/hybrid: interim Soniox text is growing.
  /// fullOnDevice: Whisper has no interims — placeholder bubble + Listening…
  /// until the final transcript commits (then this flag is cleared).
  static const String userTranscriptStreamingKey = 'userTranscriptStreaming';

  /// Soft label under the live user bubble while STT is still in progress.
  static const String userTranscribingHintLabel = 'Listening…';

  /// Metadata — speaker display name of a committed "Capturing for memory"
  /// turn (fullOnDevice only). Present ⇒ the row is a note transcript, not a
  /// Noa conversation turn. Value is [captureSpeakerYouLabel] or `Person N`.
  static const String captureSpeakerKey = 'captureSpeaker';

  /// Display name for the enrolled user in a note transcript.
  static const String captureSpeakerYouLabel = 'You';

  /// Metadata flag — server TTS failed for this agent reply (hybrid / cloud
  /// `assistant_error` stage `tts_error`). The text is final and correct; only
  /// the spoken audio is missing. Cleared if a server retry does play audio.
  static const String agentReplyVoiceUnavailableKey =
      'agentReplyVoiceUnavailable';

  /// Soft label under an agent bubble whose voice reply could not be played.
  static const String agentVoiceUnavailableHintLabel =
      'Voice unavailable — reply shown as text';

  /// Soft labels under a user bubble while Noa's room is down.
  static const String userSendConnectingHintLabel = 'Reconnecting…';
  static const String userSendOfflineHintLabel = 'Not sent · Noa not connected';
  static const String userSendFailedHintLabel = 'Not sent';
  static const String userSendResendLabel = 'Resend';

  /// Persisted typewriter progress for the active cinematic message.
  static const String cinematicRevealedCharsKey = 'cinematicRevealedChars';

  /// Set when cinematic finished — prevents re-animation on rebuild or new turns.
  static const String cinematicSettledKey = 'cinematicSettled';

  // Defaults
  static const int defaultMaxSessions = 10;
  static const int defaultMaxChunksPerSession = 2000;

  /// Off: Noa conversation text is not written to disk (privacy — nothing in
  /// the app reads these logs back). The kept transcript lives in memory only.
  static const bool transcriptionLoggingEnabledDefault = false;
  static const bool remoteSyncEnabledDefault = false;

  /// Default selected tab for the chat logs / transcription UI.
  static const String defaultLastTab = 'transcriptions';

  // UserPrefs keys
  static const String prefsMaxSessionsKey = 'lk_max_sessions';
  static const String prefsMaxChunksKey = 'lk_max_chunks';
  static const String prefsLoggingEnabledKey = 'lk_logging_enabled';
  static const String prefsRemoteSyncEnabledKey = 'lk_remote_sync_enabled';
}
