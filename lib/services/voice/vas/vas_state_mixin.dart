part of 'package:noa/services/voice_activity_service.dart';

// ── VAS constants (library-private; shared by every VAS mixin) ─────────────
// Hoisted from `static` members so they stay reachable through `on`.
// ── Model identifiers ──────────────────────────────────────────────────────
const _vadModel = ModelConstants.vadModelName;
const _wwModel = ModelConstants.wakeWordModelName;

// ── Pipeline constants ─────────────────────────────────────────────────────
const int _vadChunkSamples = 512; // ~32 ms @ 16 kHz

// After _transitionToListening, fire a fast idle-reset after this many
// SILENCE frames (~1.6 s @ 32 ms) to flush TTS-biased RNN state before
// the first "Hey Noa" attempt. Once fired it reverts to the normal
// _vadIdleResetInterval cadence.
const int _postTransitionFastResetFrames = 50; // ~1.6 s

// Max consecutive silence frames allowed mid-utterance before resetting
const int _onsetGapTolerance =
    5; // 5 x 32 ms = 160 ms -- covers observed Hey->Noa phoneme gap
const int _wwChunkSamples = 1280; // ~80 ms @ 16 kHz
// After WW fires, discard this many samples to trim the 'Hey Noa' tail
// from the STT accumulation buffer (avoids Whisper echoing the wake word).
const int _wwBlankSamples = 800; // ~50 ms @ 16 kHz
// Pre-fill the STT buffer with this many samples of recent audio when WW
// fires, so the first words after 'Hey Noa' are captured by Whisper.
// Idle VAD state reset: after this many consecutive silence frames with no
// WW activity, reset the Silero hidden state to prevent drift.
// 500 frames × 32ms ≈ 16 s between periodic Silero state resets.
const int _vadIdleResetInterval = 500;
// Silence frames for form-fill end-of-speech detection.
// 45 frames × 32 ms ≈ 1.44 s — matches the normal STT path.
const int _formFillSilenceFrames = 45;
// Speech onset threshold for form-fill (lower than WW — user is directly prompted).
// 2 frames × 32 ms = 64 ms.
const int _formFillOnsetFrames = 2;
// Silence frames for normal userSpeaking end-of-speech detection.
// Deaf window after agent finishes speaking (Halo / BT route).
// 10 × 32 ms = 320 ms — suppresses mic startup echo.
const int _agentFinishDeafFramesDefault = 10;
// Phone speaker + Halo mic: room reverb tail after local TTS playout.
const int _speakerPostTtsDeafMinMs = 1000;
const int _speakerPostTtsDeafMaxMs = 2500;
const int _speakerPostTtsDeafBaseMs = 600;
const double _speakerPostTtsDeafScale = 0.35;

/// Phone (glassless) mode: fixed post-TTS deaf window. The scaled speaker
/// window (up to 2.5 s) swallowed the user's first words after every reply
/// once it was actually enforced (device log 2026-09-22 04:24, "Today.").
const int _phoneModePostTtsDeafMs = 600;
const int _haloPostTtsDeafMinMs = 1200;
const int _haloPostTtsDeafMaxMs = 4500;
const int _haloPostTtsDeafBaseMs = 800;
const double _haloPostTtsDeafScale = 0.45;
const int _vadFrameMs = 32;
const int _recentAudioMax = 32000;
Duration get _formOnsetTimeout => Duration(
  seconds: PipelineConfig.formFillOnsetTimeoutSecForSpeechTier(
    usesOnDeviceSpeech: VasCapability.isOnDeviceSpeechSupported(),
  ),
);
Duration get _formInactivityTimeout =>
    const Duration(seconds: PipelineConfig.formFillInactivityTimeoutSec);

Duration get _wwWallClockTimeout =>
    const Duration(seconds: PipelineConfig.wwTimeoutSec);

// ── Scattered per-section constants ─────────────────────────────────────────
const Duration _overlayEndDebounce = Duration(milliseconds: 200);
const Duration _listeningGuardDebounce = Duration(milliseconds: 300);
const Duration _postOverlayMicWatchdogDelay = Duration(seconds: 2);
const Duration _glasslessMicLivenessInterval = Duration(seconds: 3);
const Duration _glasslessMicStaleThreshold = Duration(seconds: 4);
const int _standbyAudioPendingMax = 48;

/// ~384 ms @ 32 ms/frame — ignore VAD onset after tap/IMU standby wake.
const int _postStandbyVadSuppressFrameCount = 12;

/// Shared mutable state for every VAS mixin (formerly section S0 of
/// [VasOperationsMixin]). Behaviour mixins declare
/// `on _$VoiceActivityService, VasStateMixin` so the fields resolve without
/// abstract redeclarations.
mixin VasStateMixin on _$VoiceActivityService {
  // ── Cross-mixin methods (implemented by the behaviour mixins) ──
  // VasOperationsMixin
  void _clearPostTtsEchoGuard();
  void _deferStandbyEvaluateVoiceIdleSilence();
  void _deferStandbyOnListeningStarted();
  void _deferStandbyOnListeningStopped();
  void _deferStandbyRecordSpeechActivity({bool confirmedSpeech = false});
  double _standbyGraceWakeWordThreshold();
  Future<void> ensureCapturingListening({required String reason});
  void resumeInference({
    bool afterTts = false,
    bool preserveRecentAudio = false,
    bool preserveWwBuffer = false,
    bool force = false,
  });
  // _VasAudioIngressMixin
  void _armBargeSidRejectCooldown();
  double _effectiveBargeInWakeWordThreshold();
  double _effectiveBargeSidMinRms();
  double _effectiveInterruptionVadThreshold();
  double _idleWakeWordThreshold();
  bool _interruptionRmsAllowsChunk(double rms);
  double _interruptionRmsFloor();
  bool _isBargeSidRejectCooldownActive();
  bool get _isGlasslessVasSession;
  bool _isHaloBleOutputRoute();
  bool _isHaloMicWithPhoneSpeakerOutput();
  bool _isPhoneSpeakerOutputRoute();
  void _logUserTurnOpened(
    String via, {
    double? prob,
    double? rms,
    // ignore: unused_element_parameter
    int? sttSamples,
  });
  void _noteBargeReject(String reason);
  bool _shouldApplyInterruptionRmsGate();
  bool _shouldRecordSpeechForStandby(double vadProb);
  int _wwConsecutiveChunksRequired();
  // _VasVadMixin
  void _abandonEmptyUserTurn({required String reason});
  bool _isInBargeListenGrace();
  bool _isSmartTurnWakeHoldOpen();
  bool _liveTextIsTrustedSpeech(SttAudioService stt);
  void _maybeRefreshUserSpeakingFallback();
  void _maybeReleaseBargeGrace();
  void _maybeReleaseBargeGraceOnSilence();
  void _maybeSplitTurnOnPauseResume();
  List<double> _pcmForSmartTurnEot(SttAudioService stt);
  Future<void> _runVadAndTurnTracking();
  bool _shouldKeepHybridManualWhileSmartTurnReloads();
  int _smartTurnBufferMs();
  List<double> _smartTurnWindowPcm();
  // _VasSmartTurnMixin
  void _ensureSmartTurnPolicy();
  void _feedPostCommitCarry(List<double> samples);
  void _feedSmartTurnPolicy({required bool voiced, required double speechProb});
  Future<void> _finishUserTurnAfterEot({
    required String reason,
    bool continueListening = false,
  });
  bool _isAgentSpeechBlockingSmartTurnCommit();
  List<double> _prefillWithPostCommitCarry();
  List<double> _prependFrozenPostCommitCarry(List<double> seed);
  double _smartTurnPolicyVoicedProb();
  // _VasHybridTurnMixin
  bool _clientOwnsHybridManualEot();
  Future<void> _finishUserTurnAfterEotBody({
    required String reason,
    required bool continueListening,
  });
  void _openHybridManualTurnIfNeeded();
  void _rearmHybridListeningTurn({required String reason});
  void _resetSmartTurnEotState();
  Future<void> _revertHybridManualTurnsIfNeeded({required String reason});
  Future<void> _sealOrCancelHybridManualTurn({required String reason});
  bool _shouldUseHybridManualTurns();
  Future<void> _syncHybridManualTurnsIfNeeded({required String reason});
  // _VasSpeakerVerifyMixin
  double _effectiveWakeWordThreshold();
  void _resetAfterSpeakerReject({required bool bargeIn});
  void _resetWakeWordThresholdState();
  Future<bool> _verifySpeakerForWakeFire({required bool bargeIn});
  // _VasBargeInMixin
  double _bargeDuckFrameProb(
    List<double> chunk, {
    required double rawVadProb,
    required double prob,
  });
  Future<void> _beginStopThenVerifyBarge({required String reason});
  void _dropBargeForGoodbye();
  Future<void> _clearHybridSpeechAfterGoodbye();
  void _cancelSoftBargeDuck({required bool restore});
  void _cancelStopThenVerify({required bool discard});
  void _noteBargeMicWindow({
    required double rawVadProb,
    required double gatedProb,
    required double rms,
  });
  void _onAgentSpeakingStart();
  Future<void> _onBargeInWakeWordAccepted();
  void _updateBargeDuckConfirm(double prob);
  void _updateEarlyDuck({required double rms, required double prob});
  // _VasBargeConfirmMixin
  Future<void> _commitStopThenVerifyBarge();
  Future<void> _confirmRealtimeInterruption();
  bool _isBargeInWwScoringActive();
  void _keepRejectedBargeSpeech();
  void _resetBargeInState();
  // ignore: unused_element_parameter
  void _startCapturingInterruptionSpeech({bool prefillRecent = true});
  void _stopCapturingInterruptionSpeech();
  void _trimListeningWwBuffer();
  Future<void> _updateBargeInDirectConfirm(double prob);
  // _VasTransitionsMixin
  void _endConversingListeningBubble({required String reason});
  void _interruptConversingForOverlay();
  Future<void> _processWakeWord({bool bargeIn = false});
  void _transitionToListening({bool toggleLK = true});
  void _transitionToVAD();
  // ignore: unused_element_parameter
  void _transitionToWakeWord({bool bargeIn = false});

  final Logger _log = Logger('VoiceActivityService');

  /// [VoiceSessionMode] cached at [start] / [startGlassless]. The mode is
  /// resolved once per session by LiveKit (`_bindDeviceForSession` /
  /// `initializeGlassless`) before VAS starts, and every rebind goes through
  /// `stop` → `start*`, so a field read is equivalent to
  /// `ref.read(voiceSessionModeProvider)` on the per-frame path and cheaper.
  VoiceSessionMode _sessionMode = VoiceSessionMode.hybridListening;

  // ── Runtime ─────────────────────────────────────────────────
  RxAudio? _rxAudio;
  StreamSubscription<Uint8List>? _audioSub;
  StreamSubscription<Uint8List>? _lc3DecoderSub;

  // ── Pipeline mutex ─────────────────────────────────────────────────────────
  Future<void>? _processingFuture;

  /// BLE head-start and LiveKit VAS load both call [preloadModels]. Only one
  /// load runs; everyone else awaits this future so we never no-op-return
  /// while phase is still [VoiceActivityPhase.loading].
  Future<void>? _preloadModelsFuture;

  bool _inferSuspended = false;

  /// True when [suspendInference] was called for on-device TTS playback.
  /// Interruption VAD/WW must keep running during this window .
  bool _inferSuspendedForTts = false;

  // ── Audio buffers ──────────────────────────────────────────────────────────
  final List<double> _vadBuffer = [];
  final List<double> _wwBuffer = [];

  final Queue<double> _recentAudio = Queue<double>();

  /// Speech heard while Whisper decodes a sealed full on-device turn.
  final PostCommitCarry _postCommitCarry = PostCommitCarry();

  // ── VAD state ──────────────────────────────────────────────────────────────
  int _speechFrameCount = 0;
  int _silenceFrameCount = 0;

  /// Throttle [refreshUserSpeakingFallback] (~1 s @ 32 ms frames).
  int _userSpeakingFallbackRefreshFrames = 0;
  // Counts consecutive silence frames while in idle VAD (no speech detected).
  // Periodically resets the Silero hidden state to prevent drift.
  int _idleSilenceFrameCount = 0;
  // First infer must send reset_state=true for a clean Silero RNN state.
  int _onsetGapFrames = 0;

  // Set to _postTransitionFastResetFrames after _transitionToListening and
  // initial [start]/[startGlassless] (post model load).
  // When > 0, the first batch of silence frames triggers an early VAD reset
  // to clear TTS-biased hidden state before the user speaks "Hey Noa".
  int _postTransitionSilenceFrames = 0;
  // MUST start true so the first infer call sends reset_state=true,
  // giving Silero a clean RNN hidden state.
  bool _vadNeedsReset = true;
  bool _inWakeWordPhase = false;
  bool _speechOnsetConfirmed = false; // true = listeningWakeWord mode

  void _setSpeechOnsetConfirmed(bool value) {
    if (_speechOnsetConfirmed == value && state.speechOnsetConfirmed == value) {
      return;
    }
    _speechOnsetConfirmed = value;
    if (value) {
      _beginConversingLatencyTurnIfNeeded();
    }
    if (state.speechOnsetConfirmed != value) {
      state = state.copyWith(speechOnsetConfirmed: value);
    }
  }

  /// Latency panel measures conversing turns only. Capturing WW scoring
  /// must not pin T0 — that is what showed 256 s for a ~5 s Whisper clip.
  void _beginConversingLatencyTurnIfNeeded() {
    try {
      if (ref.read(liveKitControllerProvider).sessionPhase ==
          SessionPhase.capturing) {
        return;
      }
    } catch (_) {}
    final mode = ref.read(voiceSessionModeProvider);
    final isHalo = !ref.read(glasslessModeNotifierProvider);
    final tracker = ref.read(voiceTurnLatencyTrackerProvider.notifier);
    tracker.ensureOpenUtteranceTurn(
      mode: mode,
      device: isHalo ? 'Halo' : 'Phone',
      route: UserPrefs().audioOutputRoute,
    );
    tracker.recordUserSpeechStart();
  }

  void _setDeviceStandbyActive(bool value) {
    _deviceStandbyActive = value;
    if (state.deviceStandbyPaused != value) {
      state = state.copyWith(deviceStandbyPaused: value);
    }
  }

  // ── Wake word state ────────────────────────────────────────────────────────
  // Seeded once at model load. Re-armed only after a successful "Hey Noa"
  // detection (clears lingering embeddings) or on barge-in / model reload —
  // not on every VAD onset or return to listening.
  bool _wwNeedsReset = false;
  // Samples remaining to discard after WW fires (trims the 'Hey Noa' tail).
  int _wwSamplesToDiscard = 0;
  // Wall-clock start time of the current WW detection window.
  // Null when not in WW mode.
  DateTime? _wwStartedAt;

  /// After standby wake, cap WW threshold so VAD speech does not push it too high.
  DateTime? _postStandbyWwGraceUntil;

  /// Speaker-id verify in flight — drop re-fires while embedding runs.
  bool _speakerCheckInFlight = false;

  double? _lastBargeSidScore;

  /// Suppress barge SID re-verify spam after reject / early sid_rms.
  DateTime? _bargeSidRejectCooldownUntil;

  /// Last barge verify reject reason (avoids double-counting in confirm).
  String? _lastBargeVerifyRejectReason;

  bool _standbyWakePassthrough = false;

  /// Apple/Android SmartTurnPolicy — DNN EOT (hybrid COMMIT + full Whisper).
  SmartTurnPolicy? _smartTurnPolicy;

  /// Voiced ms this turn (prob >= vadThreshold) for minSpeechMs.
  int _smartTurnVoicedMs = 0;

  /// Any frame at soft VAD (prob >= vadNegThreshold) since the last EOT reset.
  /// [_smartTurnVoicedMs] only counts prob >= 0.5, so a quiet Halo talker can
  /// leave it at 0 while genuinely speaking — this latches instead.
  bool _sawAnyVoiceSinceEotReset = false;

  /// Idle-wake hold-open (Apple wakeMinListenSec) — null = not holding.
  DateTime? _smartTurnHoldOpenUntil;

  /// When the idle-wake hold was armed; with [_wakeHoldVoicedMs] it releases
  /// the hold on speech evidence ([SmartTurnLocalEndpointing.wakeHoldOpen]).
  DateTime? _smartTurnHoldOpenStartedAt;

  /// Strong-speech ms heard since the wake hold was armed.
  int _wakeHoldVoicedMs = 0;

  /// When the Smart Turn policy last classified COMMIT (turn watchdog).
  DateTime? _smartTurnPolicyCommittedAt;

  /// Frames since the last policy-voiced frame (full on-device hard cap).
  int _hardCapSilenceFrames = 0;

  /// Last policy silence run seen, in frames (full on-device speculative
  /// pause / snapshot timing and the finish's confirmed-silent tail).
  int _policySilenceFramesSeen = 0;

  /// True while [_completeUserTurnFromEot] is running (policy onCommit).
  bool _smartTurnCommitInFlight = false;

  /// Lexical vetoes spent on the open hybrid turn (at most one).
  int _hybridLexicalVetoCount = 0;

  /// Monotonic client `turn_seq` for hybrid manual endpointing (`commit_turn`).
  ///
  /// Starts at the clock, not 0: after an app restart the agent session can
  /// still be alive and drops any seq it has already passed as a duplicate.
  int _hybridTurnSeq = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  int _hybridEmptySttCommitSkips = 0;

  /// Seq for the open (uncommitted) hybrid turn, if any.
  int? _pendingHybridTurnSeq;

  /// True between hybrid conversing open and commit/cancel.
  bool _hybridTurnOpen = false;
  bool _hybridSealInFlight = false;

  /// Wall-clock when the current hybrid manual turn opened (max-utterance EOT).
  DateTime? _hybridTurnOpenedAt;

  /// Last frame where speechProb ≥ vadThreshold (wall-clock silence EOT).
  DateTime? _lastStrongSpeechAt;

  /// The Smart Turn policy's speech clock (latency box): its last confident
  /// frame, and the first frame of the silence run after it. Kept across a
  /// split or commit veto; cleared when a new user turn opens.
  DateTime? _policyLastVoicedAt;
  DateTime? _policySilenceStartedAt;

  /// Full on-device / hybrid: when the open user turn started (max utterance).
  DateTime? _localUserTurnOpenedAt;

  /// True after a successful `configure_turns(manual)` this LiveKit session.
  bool _hybridManualTurnsConfigured = false;

  /// Guards overlapping vad-silence / smart-turn finish calls.
  bool _finishUserTurnInFlight = false;

  /// After hybrid EOT (automatic/sealed), ignore silence gates until speech returns.
  bool _hybridSilenceEotLatched = false;

  /// Wall-clock start of the current continuous silence pause (max-silence).
  DateTime? _smartTurnPauseStartedAt;

  /// After AAD wake, ignore WW silence-dismiss until this time.
  DateTime? _aadStandbyWwSilenceHoldUntil;

  // Deaf window: ignore VAD speech events for the first N frames after the
  // agent finishes speaking (mic restart produces startup noise/echo).
  // Each VAD frame = 512 samples @ 16 kHz = 32 ms.
  int _postResponseDeafFrames = 0;

  /// When the last agent reply ended (post-response started). Diagnostics
  /// only — read by [_logUserTurnOpened].
  DateTime? _postResponseStartedAt;

  /// Last on-device TTS utterance length — scales speaker-route echo guard.
  int _lastTtsPlaybackMs = 0;

  /// Wall-clock start of the current agentSpeaking phase (cloud duration fallback).
  DateTime? _agentSpeakingWallClockStart;

  /// Keep AC-RMS interruption gate active through deaf + hangover after TTS.
  DateTime? _postTtsRmsHangoverUntil;

  /// Consecutive speech frames in postResponse before arming STT (onset).
  int _postResponseSpeechFrames = 0;

  int _postResponseDeafSpeechFrames = 0;

  // ── Barge-in (real-time interruption) ─────────────────────────────────────
  /// Idle-equivalent WW window while agent is speaking (same VAD/WW as listening).
  bool _bargeInWakeWordMode = false;

  /// VAD-gated: WW infer only while recent interruption VAD is speech-positive.
  bool _bargeInWwGateOpen = false;

  /// Glasses-mic no-WW barge-in: consecutive interruption-VAD speech frames.
  int _bargeInDirectSpeechFrames = 0;

  /// Consecutive below-threshold frames before speech confirm counter resets.
  int _bargeInDirectSilenceFrames = 0;

  /// Loudest mic chunk RMS since the current barge candidate began (logged on
  /// reject, to tell a quiet user from a stray echo).
  double _bargeCandidatePeakRms = 0;

  /// Soft barge-in duck + continuation (phone TTS path only).
  DuckController? _duckCtrl;

  /// Halo BLE barge: gather/SID while TTS plays; hard-stop only on accept.
  bool _stopThenVerifyActive = false;

  /// True while an accepted barge hard-stops TTS and commits its turn, so the
  /// postResponse that stop causes can be told apart from TTS ending on its
  /// own during the gather.
  bool _stopThenVerifyHardStopping = false;

  /// Bumped on every verify begin/cancel so a SID result that returns after
  /// its verify was cancelled (and maybe replaced) is ignored.
  int _stopThenVerifyGen = 0;

  /// Phone: SID accepted, TTS ducked, waiting for continued speech.
  bool _bargeDuckConfirmPending = false;
  int _bargeDuckVoicedFrames = 0;
  int _bargeDuckSilenceFrames = 0;

  /// Duck-confirm frames voiced on raw VAD that the interruption RMS gate
  /// would have zeroed (diagnostic, logged with the outcome).
  int _bargeDuckRmsGatedFrames = 0;

  /// Phone native-engine early dip: TTS lowered on an RMS rise before VAD
  /// confirms (see [PipelineConfig.phoneEarlyDuckRms]).
  bool _earlyDuckActive = false;
  int _earlyDuckHotFrames = 0;
  int _earlyDuckQuietFrames = 0;

  /// Phone barge mic diagnostic while TTS plays: per ~1 s window, what the
  /// mic and VAD saw (logged as [VAS][BARGE_MIC]).
  int _bargeMicWinFrames = 0;
  int _bargeMicWinRawVoiced = 0;
  int _bargeMicWinGated = 0;
  double _bargeMicWinMaxRaw = 0;
  double _bargeMicWinMaxRms = 0;

  /// Phone on the native VP engine: SID and the duck-confirm run together
  /// from the duck on; TTS stops once both pass.
  bool _bargeParallelVerify = false;

  /// First SID result of a parallel verify (null while it runs).
  bool? _bargeParallelSidOk;

  /// The duck-confirm reached its continued-speech target.
  bool _bargeParallelContinued = false;

  /// Use softer SID RMS while verifying the barge clip.
  bool _stopThenVerifySidSoftRms = false;
  Timer? _stopThenVerifyTimer;

  /// After barge accept, skip pause-resume / smart-turn / vad-silence seals
  /// so TTS-bleed clips are not Whisper'd into empty turns (dead air).
  DateTime? _bargeListenGraceUntil;

  /// Strong-speech ms seen since the barge grace was armed.
  int _bargeGraceVoicedMs = 0;

  /// Silence ms since the last strong frame (or since the barge when none
  /// followed it). Releases the grace for one-word interrupts.
  int _bargeGraceSilenceMs = 0;

  /// SID score of the barge that stopped TTS (verify-then-stop only).
  double? _acceptedBargeSidScore;

  /// The barge grace ended on silence with almost no speech behind the cut —
  /// the shape of the agent's own echo being accepted (see
  /// [SmartTurnLocalEndpointing.shouldDropLikelySelfBarge]).
  bool _bargeGraceEndedShort = false;

  /// The open local turn was seeded from a SID-verified barge clip, so the
  /// capture holds speech even when no VAD frame after the barge was voiced.
  bool _turnSeededByBarge = false;

  /// The open turn was reopened by the lexical veto and nothing was said
  /// during the decode (empty post-commit carry).
  bool _lexicalReopenWithoutCarry = false;

  /// Soft-voiced frames (prob ≥ vadNegThreshold) since the last EOT reset.
  /// With [_smartTurnVoicedMs] this is the evidence that a wake turn carried
  /// speech before its EOT is allowed to run Whisper.
  int _softVoicedFramesSinceEotReset = 0;

  /// Loudest strong-voiced frame (AC-RMS) since the last EOT reset. A voice
  /// across the room passes the VAD but stays under the route's barge floor;
  /// the user's own mic never does.
  double _turnPeakVoicedRms = 0;

  /// The post-response early arm opened this Whisper capture on one VAD frame
  /// and the onset has not confirmed yet.
  bool _postResponseEarlyArmed = false;
  int _postResponseEarlyArmSilenceFrames = 0;

  final List<double> _interruptionSpeechBuffer = [];
  bool _capturingInterruptionSpeech = false;

  /// Speech from barge tries that SID rejected while TTS kept playing. The
  /// owner is often rejected once or twice before a later try passes; without
  /// this, their first words were thrown away with the rejected try.
  List<double>? _bargeCarrySamples;

  /// Absolute mic position ([_micSamplesTotal]) where [_bargeCarrySamples] ends.
  int _bargeCarryEndPos = 0;
  DateTime? _bargeCarryAt;

  /// Carry joined onto the current interruption capture (gap filled, overlap
  /// removed) — prepended to the full on-device STT seed on accept.
  List<double> _bargeSeedPrefix = const [];

  /// dBFS per 100 ms of the 1 s just before this capture's kept look-back
  /// (what the interrupt never sees) — logged on accept as [BARGE_ONSET].
  List<int> _bargeOnsetDroppedDb = const [];
  int _bargeOnsetPrefillSamples = 0;

  final AdaptiveRmsStepGate _adaptiveRmsStepGate = AdaptiveRmsStepGate();

  /// STT slice start after wake phrase.
  int? _interruptionWwSpeechOffset;

  /// Samples already in [_interruptionSpeechBuffer] when TTS hard-stopped
  /// after verify-then-stop accept — STT seed uses only post-stop tail.
  int? _interruptionPostStopOffset;
  DateTime? _interruptBlockedUntil;
  double _wwPeakProbThisWindow = 0.0;
  int _wwPrefillSamplesAtOnset = 0;
  int _wwChunksScoredThisWindow = 0;

  /// Mic samples ever appended to [_recentAudio] — absolute stream position.
  int _micSamplesTotal = 0;

  /// Absolute mic position where the open note's last clip stopped taking
  /// audio. The next clip's prefill never reaches back before it, so the
  /// previous clip's words are not transcribed twice. Null at note start.
  int? _noteClipEndAbs;

  /// A clip of the open note came back with text — one "+XP" at note end.
  bool _noteCapturedText = false;

  /// End (absolute position) of the chunk where the current above-threshold
  /// wake-word run started — the end of the spoken wake phrase.
  int? _wwPhraseEndCandidateAbs;

  /// Wake phrase end of the wake word that just fired; the full on-device STT
  /// prefill starts here so "Hey Noa" is not transcribed.
  int? _wwWakePhraseEndAbs;

  /// Set when STT sends chat text; cleared when agent starts speaking.
  /// Prevents premature re-arm to awaitingUserSpeech while Whisper/agent think.
  bool _awaitingAgentReply = false;

  /// Frozen at speech onset — WW phase uses a stable threshold.
  double? _wwThresholdAtOnset;

  /// Consecutive above-threshold WW chunks in the current normal-flow window.
  int _wwConsecutiveAboveThreshold = 0;

  // ── Form-fill STT ──────────────────────────────────────────────────────────
  Completer<String?>? _formCompleter;
  bool _formSpeechStarted = false;
  // Two-phase dynamic timeout:
  //   _formOnsetTimeoutTimer — fixed deadline from activation (user never spoke)
  //   _formInactivityTimer   — restarted on each speech frame post-onset
  Timer? _formOnsetTimeoutTimer;
  Timer? _formInactivityTimer;
  // When suspendInference() fires during an active onset countdown, we record
  // when the timer started and how much time is left so resumeInference() can
  // restore the exact remaining budget (user gets credit for time already elapsed).
  DateTime? _formOnsetStartedAt;
  Duration? _formOnsetRemaining;

  /// Open-ended form-fill (Story Mode): no onset deadline — the mic stays
  /// armed until the player speaks or the owner cancels.
  bool _formOpenEnded = false;

  /// Noa's learned endpointing for this form utterance (Story Mode). Null →
  /// the plain [_formFillSilenceFrames] rule ends the utterance.
  SmartTurnPolicy? _formSmartTurn;

  /// Voiced ms since form-fill onset, for [_formSmartTurn].
  int _formVoicedMs = 0;

  // ── Overlay debounce ───────────────────────────────────────────────────────
  Timer? _overlayEndDebounceTimer;
  bool _ttsPlayedDuringOverlay = false;
  bool _forceResetRanThisCycle = false;

  /// Debounced guard: re-assert wake-word listening when session should be live.
  Timer? _listeningGuardTimer;

  /// One-shot watchdog armed on overlay exit — recovers a stuck
  /// `_inferSuspended` or mic gate if a resume race slipped through.
  Timer? _postOverlayMicWatchdogTimer;

  /// Ends a Hybrid note at the free plan's length.
  Timer? _freeNoteTimer;

  // ── Glassless mic-liveness watchdog (phone-call / focus interruption) ─────
  /// Last phone-mic chunk timestamp — a call can pause the recorder silently.
  DateTime? _lastGlasslessChunkAt;
  DateTime? _lastSpeakerIdLoadingToastAt;
  Timer? _glasslessMicLivenessTimer;
  bool _glasslessStreaming = false;
  bool _glasslessMicRestartInFlight = false;
  bool _glasslessMicRestartDeferred = false;
  final GlasslessMicRestartGate _glasslessMicRestartGate =
      GlasslessMicRestartGate();

  /// One-shot log when barge VAD is skipped because interruption is off.
  bool _loggedBargeInterruptOffThisTurn = false;
  _GlasslessResumeObserver? _glasslessResumeObserver;

  // ── Diagnostics ────────────────────────────────────────────────────────────
  int _micChunkCount = 0;

  // ── Fatal pipeline halt flag ───────────────────────────────────────────────
  bool _pipelineHalted = false;

  /// While Halo is in device standby: BLE tap stays open, LC3 decode is off.
  bool _deviceStandbyActive = false;
  bool _deviceStandbyConfirmed = false;
  bool _standbyPrewakeDecode = false;
  bool _deviceMicRestartedWhileStandby = false;

  /// Set on Lua "AAD wake accepted" so LC3 decode can start before mic/keepalive.
  bool _standbyAadWakeImminent = false;

  /// True when wake was driven by AAD/microphone (not tap/IMU).
  bool _standbyAadVoiceWake = false;
  Future<void>? _standbyPrewakeSetupFuture;
  Future<void>? _standbyWakeFeedChain;
  Future<void>? _lc3AttachInFlight;
  final List<Uint8List> _standbyAudioPending = [];

  int _standbyPrewakeBlePackets = 0;

  /// VAD frames to skip after standby wake — blocks spurious onset on mic warm-up.
  /// Firmware (`feat/aec`) already snips the ~20 ms PDM pop; do not trim in-app.
  int _postStandbyVadSuppressFrames = 0;

  // AAD standby overlap stride: [StandbyConfig.aadPrewakeWwStrideSamples].

  // ── Moved from S3 so the cleanup path in the core mixin can reach it ─────
  Timer? _aadWwArmPcmTimer;
}
