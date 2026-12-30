part of '../livekit_controller.dart';

// =============================================================================
// Configuration constants — all tuneable values in one place
// =============================================================================

class LiveKitConfig {
  // Topics
  static const String audioTopic = 'user_audio';
  static const String imageTopic = 'user_image';
  static const String transcriptionTopic = 'lk.transcription';
  static const String chatTopic = 'lk.chat';
  static const String sessionTopic = 'lk.agent.session';

  /// Agent events (`quota_exceeded`, `assistant_error`, …).
  static const String noaEventTopic = 'noa.event';

  /// Passive GPS fixes for the agent + Narrative pipeline.
  static const String userLocationTopic =
      LiveKitAgentConstants.userLocationTopic;

  static const Duration locationMaxInterval = LocationConstants.updateInterval;

  /// On-device VLM captions for Narrative (`captionClip` dev tier), optionally
  /// carrying the on-device caption embedding as extra fields on the same
  /// payload. Assistant never reads this topic — raw [imageTopic] only during
  /// conversing.
  static const String imageCaptionTopic = 'user_image_caption';

  /// Ambient on-device STT while capturing (Narrative only — not the model).
  static const String userCapturedSpeechTopic =
      LiveKitAgentConstants.userCapturedSpeechTopic;

  // Frame resolution settings
  static const int frameResolution = 720;
  static const String frameQualityLevel = 'MEDIUM';
  static const int frameQualityIndex = 2; // 0..4 => VERY_LOW..VERY_HIGH

  // Halo resolution settings
  static const int haloResolution = 640;
  static const String haloQualityLevel = 'MEDIUM';
  static const int haloQualityIndex = 2; // 0..4 => VERY_LOW..VERY_HIGH

  // Connection / retry
  /// Non-VAS (Android cloud STT): max wait for agent WebRTC audio track.
  static const Duration connectionTimeout = Duration(seconds: 10);
  static const int maxConnectionRetries = 5;
  static const Duration baseRetryDelay = Duration(seconds: 2);
  static const int apiMaxRetries = 3;

  // Quick retry after a failed first join. Two attempts: first always uses a
  // freshly minted token (see _retryJoinRoomQuickly). ICE/network is covered
  // by maxConnectionRetries. Do not raise without revisiting connect timeouts
  // (15s each) — worst-case "Connecting…" budget depends on this count.
  static const int quickJoinMaxRetries = 2;
  static const Duration quickJoinBaseDelay = Duration(seconds: 1);

  // Audio buffering (non-VAS cloud path)
  static const int audioBufferMaxChunks = 100;

  /// LiveKit `DataPacketBuffer` drops oldest packets above 1000. Never
  /// reliable-flush more than this in one shot or Soniox only hears the tail.
  static const int reliableFlushMaxChunks = 800;

  // Photo capture
  static const Duration photoFirstCaptureDelay = Duration(seconds: 1);

  /// Periodic JPEG cadence — Halo, Frame, and phone; Android and iOS.
  static const int photoCapturingIntervalSeconds = 60;
  static const int photoConversingIntervalSeconds = 30;

  static int photoIntervalSecondsFor(SessionPhase sessionPhase) {
    if (sessionPhase == SessionPhase.conversing) {
      return photoConversingIntervalSeconds;
    }
    return photoCapturingIntervalSeconds;
  }

  /// Halo capture timeout — skip overlapping periodic captures until cleared.
  static const Duration photoCaptureInFlightTimeout = Duration(seconds: 20);

  /// `request_photo` RPC: fail after this long with no JPEG. Same 10 s the
  /// agent allows for the image, and under LiveKit's 15 s RPC limit (past that
  /// the RPC is dropped and the turn is dead air). Good captures take
  /// 2.3–4.6 s; a standby wake plus a slow BLE transfer can need more. The
  /// no-camera case does not wait at all — it fails at once.
  static const Duration photoRpcTimeout = Duration(seconds: 10);

  // Utterance flush silence timeout
  static const Duration utteranceFlushTimeout = Duration(seconds: 10);

  // Room-ready polling
  static const Duration roomReadyPollInterval = Duration(milliseconds: 20);
  static const Duration roomReadyDefaultTimeout = Duration(seconds: 2);

  // Circuit breaker
  static const int circuitBreakerMaxFailures = 3;
  static const Duration circuitBreakerBackoff = Duration(seconds: 10);

  // Reconnection polling interval (after network loss)
  static const Duration reconnectionPollInterval = Duration(seconds: 10);

  // Audio route values — canonical values defined in AudioConstants.
  // LiveKitConfig re-exports them as convenience aliases so callers that
  // already import livekit_controller.dart need no additional import.
  static const String audioRouteSpeaker = AudioConstants.speaker;
  static const String audioRouteNone = AudioConstants.none;
  static const String audioRouteBluetooth = AudioConstants.bluetooth;
  static const String audioRouteHeadphones = AudioConstants.headphones;
  static const String audioRouteEarpiece = AudioConstants.earpiece;
  static const String audioRouteAuto = AudioConstants.auto;

  // PCM defaults (uplink resampling)
  static const int pcmDefaultSampleRate = 8000;
  static const int pcmHighSampleRate = 24000;

  // ── Agent downlink (WebRTC audio track) ────────────────────────────────────
  // Assistant audio is always delivered on the agent's WebRTC audio track
  // (canonical `set_output_mode` wire value: `audio`). Halo/BLE routes tap
  // decoded PCM via
  // [RemoteAudioTrack.addAudioRenderer]; phone and glassless use native WebRTC
  // playout on the device speaker/headphones.

  /// Halo speaker LC3 rate (firmware: 8 or 16 kHz). Matches
  /// [DeviceController.haloSpeakerLc3SampleRateHz] and Lua `frame.speaker.start`.
  static const int pcmHaloSpeakerSampleRate = 16000;

  /// Sample rate we request from livekit's `addAudioRenderer` tap. Matches the
  /// Halo LC3 rate so renderer PCM feeds the encoder directly — no resampling.
  static const int rtcRendererSampleRate = pcmHaloSpeakerSampleRate;

  /// Peak abs (16-bit LE) below which an RTC renderer frame is treated as
  /// silence. WebRTC continuously delivers decoded frames even when the agent
  /// is idle; codec noise is non-zero but inaudible.
  static const int rtcPcmSilenceThreshold = 400;

  /// Peak abs required to start [AgentSpeaking] from PCM when the cloud
  /// `lk.agent.state` has not already flipped to speaking.
  static const int rtcPcmSpeechStartThreshold = 1500;

  /// After the agent stops (last speech-level RTC frame, or cloud
  /// `lk.agent.state` → `listening`), keep [AgentSpeaking] true just long
  /// enough for the Halo playback pipeline to drain — renderer → LC3 encoder →
  /// packet pacer → BLE → Halo speaker buffer (~300–500 ms, see
  /// [DeviceController.startHaloSpeakerOutput] warm-up). This holds the mic
  /// gate closed so the Halo mic does not re-capture the agent's own tail
  /// (AEC is off during agent speech). Real-time WebRTC playout does not need
  /// cumulative utterance-length buffering; keep this tight to minimise the
  /// dead time before the user can speak again.
  static const Duration rtcPcmSpeakingTail = Duration(milliseconds: 600);

  /// Agent output mode for every route that plays agent audio (Halo, phone,
  /// glassless). Uplink-only VAS sessions use [AgentOutputMode.text] separately.
  static const AgentOutputMode agentAudioOutputMode =
      AgentOutputMode.audioWebRtc;

  /// Initial `set_output_mode`: full → text, hybrid/cloud → [agentAudioOutputMode].
  static AgentOutputMode startupOutputMode(VoiceSessionMode mode) {
    if (mode.requiresTextAgentOutputMode) {
      return AgentOutputMode.text;
    }
    return agentAudioOutputMode;
  }

  /// ~3 s of 16 kHz PCM buffered before hybrid conversing for cloud STT.
  static const int hybridUplinkPrefillMaxBytes = 16000 * 2 * 3;

  /// Hybrid: short coalesce so live words paint quickly without per-keystroke
  /// rebuild storms. Full interim text each flush — no typewriter catch-up.
  static const Duration cloudUserBubbleCommitDelay = Duration(milliseconds: 80);

  /// Refresh barge-in PCM suppress if cloud is still speaking past this.
  /// Also triggers a listen-nudge so STT re-arms instead of going deaf.
  static const Duration bargeInPcmSuppressMax = Duration(seconds: 8);

  /// Sub-audible 10 ms frames (~10 s) before dropping a latch that never
  /// heard audible TTS (LLM gap before audio). Only a wedged latch trips it.
  static const int agentLatchSilentFrameLimit = 1000;

  /// After audible TTS was heard, drop the transcript latch after this many
  /// silent 10 ms frames (~800 ms). Needed when `lk.agent.state` never arrives
  /// — otherwise soft-speaking + silent frames keep the rainbow alive forever.
  static const int agentLatchPostSpeechSilentFrameLimit = 80;

  /// Sub-audible 10 ms frames (~5 s) during `speaking` before the Halo tap
  /// re-attaches. A dead track still delivers frames (all zeros), which
  /// evades the arrival-based watchdog.
  static const int haloTapZeroSignalFrameLimit = 500;

  /// Reply audio still in the WebRTC jitter buffer when the agent reports
  /// `listening` is sent to Halo for this long.
  static const Duration haloReplyTailWindow = Duration(milliseconds: 300);

  /// Time for the last tail frames to leave the LC3 encoder before the Halo
  /// stream is told to finish (a later frame would cancel the finish).
  static const Duration haloReplyTailEncodeSlack = Duration(milliseconds: 100);

  /// Let LC3 TX drain before speech-wave OFF.
  static const Duration haloSpeechWaveOffDelay = Duration(milliseconds: 500);

  /// Give up waiting for TX idle and send wave-OFF anyway.
  static const int haloSpeechWaveOffMaxRetries = 4;

  /// Agent audio plays on the phone via native WebRTC playout.
  static bool isPhoneLocalAudioRoute(String route) =>
      route == audioRouteSpeaker ||
      route == audioRouteEarpiece ||
      route == audioRouteHeadphones ||
      route == audioRouteAuto;

  /// Agent audio is LC3-encoded to Halo over BLE (`bluetooth` route only).
  static bool isHaloBleAudioRoute(String route) => route == audioRouteBluetooth;

  static bool isMutedAudioRoute(String route) => route == audioRouteNone;

  /// Phone/headphones/glassless use native ADM. Halo BLE never does —
  /// even if glasses are briefly soft-detached.
  static bool usesNativeAgentWebRtcPlayout({
    required String route,
    required bool hasConnectedDevice,
  }) {
    if (isMutedAudioRoute(route) || isHaloBleAudioRoute(route)) {
      return false;
    }
    return isPhoneLocalAudioRoute(route) || !hasConnectedDevice;
  }

  // Error history
  static const int maxErrorHistory = 30;

  // Reconnect delay after connectivity restored
  static const Duration connectivityRestoreDelay = Duration(milliseconds: 500);

  /// Ignore brief offline flaps (bg/fg, wifi↔mobile) before tearing LiveKit.
  static const Duration connectivityLossGrace = Duration(seconds: 2);

  /// Wake word while the SDK is resuming the Room: wait this long for the
  /// resume before replacing the Room with a fresh join.
  static const Duration sdkReconnectWakeWordGrace = Duration(seconds: 6);

  /// New join while a replaced Room's connect() is still running: wait this
  /// long for it to settle so it cannot finish later and kick the new Room.
  static const Duration orphanConnectSettleTimeout = Duration(seconds: 5);

  // Chat overlay typing-indicator timeout
  static const Duration chatTypingTimeout = Duration(seconds: 30);

  // Transcription log flush schedule
  static const Duration sessionChunkFlushDelay = Duration(seconds: 0);
}

// =============================================================================
// Enums
// =============================================================================

enum RoomConnectionStatus {
  disconnected,
  preparing,
  connecting,
  connected,
  reconnecting,
  failed,
  noInternet,
}

// Frame device states (managed by LiveKit controller)
enum SessionPhase {
  disconnected,
  initializing,
  idle,
  joining,
  capturing,
  conversing,
  leaving,
}

/// Internal single-flight guard for join/leave sequences.
enum _JoinPhase { idle, joining, leaving }

/// True when the current turn should use on-device TTS (VAS voice path).
/// Pass [mode] from LiveKit state — do not read voiceSessionModeProvider (circular).
bool _liveKitIsVasVoiceTurn(
  Ref ref,
  bool lastInputWasVoice, {
  required VoiceSessionMode mode,
  SessionPhase? sessionPhase,
  DateTime? textQueuedAt,
}) {
  if (mode.usesCloudAgentSpeech) {
    return false;
  }
  // In fullOnDevice, if user is in conversing mode and didn't recently send typed text,
  // it's a voice turn.
  final isConversing = sessionPhase == SessionPhase.conversing;
  final hasRecentTypedText =
      textQueuedAt != null &&
      DateTime.now().difference(textQueuedAt) < const Duration(seconds: 15);
  final conversingVoiceTurn = isConversing && !hasRecentTypedText;

  if (ref.read(glasslessModeNotifierProvider)) {
    return lastInputWasVoice || conversingVoiceTurn;
  }
  final audioRoute = ref.read(audioOutputProvider);
  final isHaloAudio = LiveKitConfig.isHaloBleAudioRoute(audioRoute);
  return lastInputWasVoice || conversingVoiceTurn || isHaloAudio;
}

/// Phone-mic glassless session: no connected Halo, dev speaker route.
///
/// Pass [sessionDevice] from [LiveKitController.state.device] when called from
/// inside the controller — never read [liveKitControllerProvider] there (self-dep).
bool _isGlasslessLiveKitSession(
  Ref ref, {
  required BrilliantDevice? sessionDevice,
}) {
  if (!ref.read(glasslessModeNotifierProvider)) {
    return false;
  }
  return sessionDevice == null;
}
