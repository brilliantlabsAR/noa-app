part of 'package:noa/services/voice_activity_service.dart';

/// Smart Turn end-of-turn policy: feeding it, silence caps, the turn
/// watchdog, local EOT fallback and the post-commit audio carry.
mixin _VasSmartTurnMixin on _$VoiceActivityService, VasStateMixin {
  @override
  void _ensureSmartTurnPolicy() {
    if (_smartTurnPolicy != null) {
      return;
    }
    _smartTurnPolicy = SmartTurnPolicy(
      probe: (window) async {
        final ready =
            ref.read(modelRegistryProvider)[ModelId.smartTurn]?.isReady ??
            false;
        final verdict = await SmartTurnDetector.evaluateEndOfTurn(
          window,
          modelReady: ready,
        );
        if (verdict.vadFallback) {
          throw StateError('smart-turn unavailable');
        }
        final probability = verdict.probability;
        if (probability == null) {
          throw StateError('smart-turn missing probability');
        }
        return probability;
      },
      windowProvider: _smartTurnWindowPcm,
      config: _smartTurnConfigForSession,
    );
    _smartTurnPolicy!.onCommit = () {
      _smartTurnPolicyCommittedAt = DateTime.now();
      _classifySmartTurnCommit();
    };
    // Pre-commit lexical check: judge the live Whisper text at the
    // moment the model would commit, but only text that covers the pause.
    _smartTurnPolicy!.lexicalCheck = () =>
        ref.read(sttAudioServiceProvider.notifier).preCommitLexicalHoldReason();
    _smartTurnPolicy!.onLexicalHold = (reason) {
      _log.info(
        '[VAS] Lexical hold before commit [$reason] — no commit, '
        '${PipelineConfig.smartTurnLexicalHoldFloorMs}ms lexical floor',
      );
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordEotReopened(vetoKind: 'pre-commit');
    };
    _smartTurnPolicy!.onProbeTimeout = () {
      _log.fine(
        '[VAS] smart-turn probe timed out '
        '(${_smartTurnPolicy?.lastInferMs}ms) — slot freed',
      );
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordSmartTurnProbeTimeout();
    };
    _smartTurnPolicy!.onProbeLaunch = () {
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordSmartTurnProbeLaunched();
    };
    _smartTurnPolicy!.onVerdict = (prob, committed) {
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordSmartTurnVerdict(
            prob: prob,
            committed: committed,
            inferMs: _smartTurnPolicy?.lastInferMs,
          );
    };
  }

  /// One SDK-shaped profile for full on-device and hybrid, at the Developer
  /// Tools "Turn patience" level (level 1 = the shipped profile). Read on
  /// every frame, so a level change applies from the next pause.
  ///
  /// Same probe timeout on both platforms: smart-turn runs on the CPU on
  /// iOS and Android (~70 ms per call per the Android SDK doc).
  SmartTurnConfig _smartTurnConfigForSession() =>
      TurnPatience.configFor(UserPrefs().turnPatienceLevel);

  /// True while live agent audio owns the turn. Sticky TTS prep must not
  /// block sealing an open user turn.
  @override
  bool _isAgentSpeechBlockingSmartTurnCommit() {
    if (_inferSuspendedForTts) {
      return true;
    }
    if (ref.read(agentSpeakingProvider)) {
      return true;
    }
    final coord = ref.read(conversationCoordinatorProvider);
    if (coord == ConversationPhase.agentSpeaking) {
      return true;
    }
    // Mid-utterance: only live TTS blocks (not prep latch).
    if (coord == ConversationPhase.userSpeaking ||
        coord == ConversationPhase.awaitingUserSpeech) {
      return ref.read(ttsAudioServiceProvider);
    }
    // Already sealed this turn — wait for reply / barge.
    if (coord == ConversationPhase.awaitingAgent && _awaitingAgentReply) {
      return true;
    }
    // Sticky TTS prep must not freeze an open user turn (live TTS checked above).
    if (ref.read(ttsAudioServiceProvider.notifier).isExpectingAgentSpeech) {
      final sttCapturingUser = ref.read(sttAudioServiceProvider);
      return !sttCapturingUser;
    }
    return false;
  }

  /// No live agent audio — lets stale/wall-clock fallbacks run while DNN held.
  bool _isAgentAudioIdle() {
    return !ref.read(agentSpeakingProvider) &&
        !ref.read(ttsAudioServiceProvider);
  }

  @override
  void _feedSmartTurnPolicy({
    required bool voiced,
    required double speechProb,
  }) {
    // Both modes (AppleSDK eaaa928): the policy counts silence from the last
    // confident frame, not the first frame under 0.2 — that soft run started
    // 100–400 ms late. Soft `voiced` still drives split, UI and fallbacks.
    final policyVoiced = speechProb >= _smartTurnPolicyVoicedProb();
    final bufferMs = _smartTurnBufferMs();
    // Before the DNN-held branch: sticky TTS prep without live audio must not
    // hold a turn past the cap either.
    if (_maybeForceHardSilenceCap(policyVoiced: policyVoiced)) {
      return;
    }
    // Stale/wall-clock still run when DNN held; live agent audio still blocks.
    if (_isAgentSpeechBlockingSmartTurnCommit()) {
      // Open user turn + no live agent audio → keep never-stuck fallbacks.
      final coord = ref.read(conversationCoordinatorProvider);
      final userTurnOpen =
          coord == ConversationPhase.userSpeaking ||
          coord == ConversationPhase.awaitingUserSpeech ||
          coord == ConversationPhase.postResponse;
      if (userTurnOpen &&
          ref.read(sttAudioServiceProvider) &&
          _isAgentAudioIdle()) {
        _maybeLocalTurnEotFallback(bufferMs: bufferMs);
      }
      return;
    }
    if (_maybeFireTurnWatchdog()) {
      return;
    }
    if (_smartTurnCommitInFlight || _smartTurnPolicy?.committed == true) {
      return;
    }
    _ensureSmartTurnPolicy();
    if (voiced) {
      _sawAnyVoiceSinceEotReset = true;
      _softVoicedFramesSinceEotReset++;
      // Speech resumed: a previous hybrid seal must not keep the local EOT
      // fallbacks latched off (the phase may never leave userSpeaking).
      _hybridSilenceEotLatched = false;
      _maybeSplitTurnOnPauseResume();
      if (_smartTurnCommitInFlight) {
        return;
      }
      // Refresh userSpeaking fallback across long monologues.
      _maybeRefreshUserSpeakingFallback();
      // Soft+ speech counts for minSpeech (quiet Halo rarely hits 0.8).
      if (speechProb >= PipelineConfig.smartTurnWallClockSpeechProb) {
        _smartTurnVoicedMs += PipelineConfig.vadFrameMs;
        _wakeHoldVoicedMs += PipelineConfig.vadFrameMs;
        _maybeReleaseBargeGrace();
        _lastStrongSpeechAt = DateTime.now();
      }
      _silenceFrameCount = 0;
      _smartTurnPauseStartedAt = null;
    } else {
      _silenceFrameCount++;
      _smartTurnPauseStartedAt ??= DateTime.now();
      _maybeReleaseBargeGraceOnSilence();
      _maybeSplitTurnOnPauseResume();
      if (_smartTurnCommitInFlight) {
        return;
      }
    }
    if (policyVoiced) {
      ref.read(sttAudioServiceProvider.notifier).markSpeechEnd();
    }
    _smartTurnPolicy!.onFrame(
      voiced: policyVoiced,
      voicedMs: SmartTurnLocalEndpointing.policyVoicedMs(
        voicedMs: _smartTurnVoicedMs,
        bargeSeeded: _turnSeededByBarge,
        minSpeechMs: PipelineConfig.smartTurnMinSpeechMs,
      ),
      bufferMs: bufferMs,
      holdOpen: _isSmartTurnWakeHoldOpen() || _isInBargeListenGrace(),
    );
    _stampPolicySpeechClock(policyVoiced: policyVoiced);
    _syncSpeculativePauseWithPolicy();
    _maybeLocalTurnEotFallback(bufferMs: bufferMs);
  }

  /// The policy's speech clock for the latency box: its last confident frame
  /// and the first frame of the silence run after it. Onset spikes and holds
  /// do not move it — exactly the frames the policy itself counted.
  void _stampPolicySpeechClock({required bool policyVoiced}) {
    final policy = _smartTurnPolicy;
    if (policy == null || policy.committed) {
      return;
    }
    final now = DateTime.now();
    if (policy.silenceMs == 0) {
      if (policyVoiced) {
        _policyLastVoicedAt = now;
        _policySilenceStartedAt = null;
      }
      return;
    }
    _policySilenceStartedAt ??= now;
  }

  /// Policy speech bar: phone mic 0.8 (SDK), Halo BLE 0.5 (quiet talkers).
  @override
  double _smartTurnPolicyVoicedProb() {
    return _isGlasslessVasSession
        ? PipelineConfig.smartTurnPolicyVoicedProb
        : PipelineConfig.smartTurnPolicyVoicedProbHalo;
  }

  /// Hard silence cap (both modes): no wake hold, barge grace, lexical hold or
  /// stuck probe may keep a turn that heard speech open past
  /// [PipelineConfig.smartTurnHardSilenceCapMs]. True when it fired.
  bool _maybeForceHardSilenceCap({required bool policyVoiced}) {
    const capMs = PipelineConfig.smartTurnHardSilenceCapMs;
    // Live agent audio owns the mic: not the user's silence.
    if (policyVoiced || !_isAgentAudioIdle()) {
      _hardCapSilenceFrames = 0;
      return false;
    }
    _hardCapSilenceFrames++;
    final silenceMs = _hardCapSilenceFrames * PipelineConfig.vadFrameMs;
    if (silenceMs < capMs) {
      return false;
    }
    // Whisper holding real words is speech the VAD may simply have missed —
    // a one-breath wake leaves the question inside the wake window, so
    // [_smartTurnVoicedMs] stays 0 and the cap would never seal the turn.
    var holdingText = false;
    try {
      final stt = ref.read(sttAudioServiceProvider.notifier);
      holdingText = stt.hasOpenTurnHeldText || stt.hasWakeTurnLiveText;
    } catch (_) {}
    if (!SmartTurnLocalEndpointing.shouldForceHardSilenceCap(
      silenceMs: silenceMs,
      capMs: capMs,
      heardSpeech: _smartTurnVoicedMs > 0 || _turnSeededByBarge || holdingText,
      finishInFlight: _finishUserTurnInFlight || _smartTurnCommitInFlight,
    )) {
      return false;
    }
    _hardCapSilenceFrames = 0;
    _log.warning(
      '[VAS] Hard silence cap — ${silenceMs}ms without speech, forcing EOT '
      '(wakeHold=${_isSmartTurnWakeHoldOpen()}, '
      'bargeGrace=${_isInBargeListenGrace()}, '
      'lexicalHold=${_smartTurnPolicy?.lexicalHoldActive}, '
      'policyCommitted=${_smartTurnPolicy?.committed})',
    );
    _smartTurnHoldOpenUntil = null;
    _bargeListenGraceUntil = null;
    unawaited(_finishUserTurnAfterEot(reason: 'hard-silence-cap'));
    return true;
  }

  /// The policy classified COMMIT but nothing is finishing the turn (a raced
  /// early return, a lost reply hold). Every known path finishes within the
  /// post-COMMIT hold; this catches the unknown ones so a turn can never stay
  /// "Listening…" forever (AppleSDK eaaa928 turn watchdog).
  bool _maybeFireTurnWatchdog() {
    final policy = _smartTurnPolicy;
    if (policy == null || !policy.committed) {
      _smartTurnPolicyCommittedAt = null;
      return false;
    }
    if (!SmartTurnLocalEndpointing.shouldFireTurnWatchdog(
      committedAt: _smartTurnPolicyCommittedAt,
      now: DateTime.now(),
      watchdogMs: PipelineConfig.smartTurnWatchdogMs,
      finishInFlight: _finishUserTurnInFlight || _smartTurnCommitInFlight,
    )) {
      return false;
    }
    _smartTurnPolicyCommittedAt = null;
    _log.warning(
      '[VAS] Turn watchdog — COMMIT (${policy.lastCommitReason}) not finished '
      'after ${PipelineConfig.smartTurnWatchdogMs}ms, forcing EOT',
    );
    unawaited(_finishUserTurnAfterEot(reason: 'turn-watchdog'));
    return true;
  }

  /// Speculative pause, the pause snapshot and the "silence confirmed" stamp
  /// follow the policy's silence run (last confident frame, onset-debounced),
  /// so they line up with the COMMIT. No-ops on hybrid (no local Whisper);
  /// with streaming Whisper the snapshot pushes the pause audio to the SDK.
  void _syncSpeculativePauseWithPolicy() {
    final policy = _smartTurnPolicy;
    if (policy == null || policy.committed) {
      return;
    }
    final frames = policy.silenceMs ~/ PipelineConfig.vadFrameMs;
    final previous = _policySilenceFramesSeen;
    if (frames == previous) {
      return;
    }
    _policySilenceFramesSeen = frames;
    final stt = ref.read(sttAudioServiceProvider.notifier);
    if (frames < previous) {
      // Resumed speech restarted the run.
      return;
    }
    if (previous < 4 && frames >= 4) {
      ref
          .read(voiceTurnLatencyTrackerProvider.notifier)
          .recordVadSilenceConfirmed();
    }
    final snapshotFrames = PipelineConfig.smartTurnPauseTriggerFrames + 2;
    if (previous < snapshotFrames && frames >= snapshotFrames) {
      stt.snapshotForEot();
    }
  }

  /// Local EOT when Smart Turn cannot seal: held clip A (split), transcript
  /// stale (hybrid), max utterance. Silence is the hard cap's job.
  void _maybeLocalTurnEotFallback({required int bufferMs}) {
    final mode = ref.read(voiceSessionModeProvider);
    if (_smartTurnCommitInFlight ||
        _finishUserTurnInFlight ||
        _hybridSilenceEotLatched ||
        _isInBargeListenGrace()) {
      return;
    }
    if (_smartTurnPolicy?.committed == true) {
      return;
    }

    // After a split the policy cannot seal clip B (voicedMs is 0, so it never
    // probes) and wall-clock cannot either (speech unproven) — only the 2 s
    // ceiling would. Clip A's held text is the real gate: it exists only once
    // Whisper finished, so clip B silent + clip A ready means nothing is left
    // to wait for. [_smartTurnVoicedMs] cannot prove clip B silent (it counts
    // prob >= 0.5 while `voiced` starts at 0.2); the soft-threshold latch can.
    // Sub-strong voice in clip B — noise, breath, a quiet talker — must first
    // go quiet again for the app's end-of-speech window; a strong frame would
    // have handed the turn back to Smart Turn, so this never cuts real speech.
    // A lexical veto also holds clip A with voicedMs 0, but its end is the
    // policy's lexical floor — committing on the first quiet frames here would
    // undo the veto.
    if (_smartTurnVoicedMs == 0 &&
        _smartTurnPolicy?.lexicalHoldActive != true) {
      var holdingClipA = false;
      try {
        holdingClipA = ref
            .read(sttAudioServiceProvider.notifier)
            .hasOpenTurnHeldText;
      } catch (_) {}
      if (PauseResumeTurnSplit.shouldCommitHeldClipEarly(
        holdingClipA: holdingClipA,
        voicedMs: _smartTurnVoicedMs,
        sawAnyVoiceSinceReset: _sawAnyVoiceSinceEotReset,
        silenceFrames: _silenceFrameCount,
        quietFrames: PipelineConfig.silenceFrames,
      )) {
        final reason = _sawAnyVoiceSinceEotReset
            ? 'held-clip-quiet-again'
            : 'held-clip-no-followup';
        _log.info('[VAS] Held clip A, clip B silent ($reason) — committing');
        unawaited(_finishUserTurnAfterEot(reason: reason));
        return;
      }
    }

    final hybrid = mode == VoiceSessionMode.hybridListening;
    final now = DateTime.now();
    const minVoiced = PipelineConfig.smartTurnMinSpeechMs;
    const minBuffer = PipelineConfig.smartTurnMinBufferMs;
    final turnOpened = hybrid
        ? (_hybridTurnOpenedAt ?? _localUserTurnOpenedAt)
        : _localUserTurnOpenedAt;
    final coordNotifier = ref.read(conversationCoordinatorProvider.notifier);
    final transcriptChars = hybrid ? coordNotifier.cloudUserTranscriptChars : 0;
    final lastTranscriptAt = hybrid
        ? coordNotifier.cloudUserTranscriptChangedAt
        : null;

    String? reason;
    // Prefer transcript-stale on hybrid.
    if (hybrid) {
      if (LocalTurnEotFallback.shouldCommitTranscriptStale(
        lastTranscriptChangeAt: lastTranscriptAt,
        transcriptChars: transcriptChars,
        now: now,
        staleMs: PipelineConfig.smartTurnTranscriptStaleMsHybrid,
        minChars: PipelineConfig.smartTurnTranscriptStaleMinCharsHybrid,
        voicedMs: _smartTurnVoicedMs,
        minVoicedMs: minVoiced,
        bufferMs: bufferMs,
        minBufferMs: minBuffer,
      )) {
        reason = 'transcript-stale';
      }
    }

    if (reason == null &&
        LocalTurnEotFallback.shouldCommitMaxUtterance(
          turnOpenedAt: turnOpened,
          now: now,
          maxUtteranceMs: PipelineConfig.smartTurnAbsoluteMaxUtteranceMs,
          bufferMs: bufferMs,
          minBufferMs: minBuffer,
        )) {
      reason = 'max-utterance';
    }

    if (reason == null) {
      return;
    }
    _log.info(
      '[VAS] $mode $reason COMMIT '
      '(bufferMs=$bufferMs, voicedMs=$_smartTurnVoicedMs, '
      'transcriptChars=$transcriptChars)',
    );
    unawaited(_finishUserTurnAfterEot(reason: reason));
  }

  /// COMMIT classified — end the turn now. Both profiles are AppleSDK style:
  /// the verdict streak is the decision, so there is no post-COMMIT hold to
  /// wait out (hybrid's own guard is the pre-`commit_turn` lexical veto).
  void _classifySmartTurnCommit() {
    if (_smartTurnCommitInFlight) {
      return;
    }
    if (_isInBargeListenGrace()) {
      _log.info('[VAS] smart-turn commit deferred — barge listen grace active');
      _resetDeferredSmartTurnCommit(reason: 'barge_grace_arm');
      return;
    }
    final patience = TurnPatience.clamp(UserPrefs().turnPatienceLevel);
    _log.info(
      '[VAS] Turn end: reason=${_smartTurnPolicy?.lastCommitReason} '
      'silence=${_smartTurnPolicy?.lastCommitSilenceMs ?? 0}ms '
      'patience=L$patience mic=${_isGlasslessVasSession ? 'phone' : 'halo'} '
      'afterBarge=$_turnSeededByBarge',
    );
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .recordEotClassified(
          commitSilenceMs: _smartTurnPolicy?.lastCommitSilenceMs ?? 0,
          policyReason: _smartTurnPolicy?.lastCommitReason,
          patienceLevel: patience,
        );
    unawaited(_onSmartTurnPolicyCommit());
  }

  /// Reset policy after barge-grace deferred a COMMIT that already classified.
  void _resetDeferredSmartTurnCommit({required String reason}) {
    _smartTurnCommitInFlight = false;
    _smartTurnPolicy?.reset();
    _resetSmartTurnEotState();
    ref.read(voiceTurnLatencyTrackerProvider.notifier).recordEotReopened();
    _log.info('[VAS] deferred smart-turn commit reset ($reason)');
  }

  /// Full on-device carry-over window: fed with every mic chunk, next to
  /// [_recentAudio]. Frozen once agent audio owns the mic (bleed) so a
  /// barge-in right after COMMIT keeps the words ([_prependFrozenPostCommitCarry]).
  @override
  void _feedPostCommitCarry(List<double> samples) {
    if (!_postCommitCarry.isActive && !_postCommitCarry.isFrozen) {
      return;
    }
    // The window only exists inside a full on-device conversing session — a
    // session end (listening, overlay reset, note-taking) must not leak.
    if (state.phase != VoiceActivityPhase.conversing ||
        ref.read(voiceSessionModeProvider) != VoiceSessionMode.fullOnDevice) {
      _postCommitCarry.clear();
      return;
    }
    if (ref.read(agentSpeakingProvider) ||
        ref.read(ttsAudioServiceProvider) ||
        ref.read(conversationCoordinatorProvider) ==
            ConversationPhase.agentSpeaking) {
      _postCommitCarry.freeze();
    }
    _postCommitCarry.add(samples);
  }

  /// Full on-device barge seed: prepend words said after COMMIT but before
  /// agent audio started. [seed] ends at the newest mic sample, so the
  /// frozen carry (which ends at agent start) is trimmed of any overlap.
  @override
  List<double> _prependFrozenPostCommitCarry(List<double> seed) {
    final carried = _postCommitCarry.takeFrozenVoiced(seed.length);
    if (carried.isEmpty) {
      return seed;
    }
    _log.info(
      '[VAS] Post-commit carry prepended to barge '
      '(${carried.length} samples, ${carried.length ~/ 16} ms)',
    );
    return [...carried, ...seed];
  }

  /// STT prefill: [_recentAudio] plus post-commit carry older than it, so
  /// words said during the Whisper decode are not lost (full on-device).
  @override
  List<double> _prefillWithPostCommitCarry() {
    final recent = _recentAudio.toList();
    final carried = _postCommitCarry.takeOlderThan(recent.length);
    if (carried.isEmpty) {
      return recent;
    }
    _log.info(
      '[VAS] Post-commit carry prepended '
      '(${carried.length} samples, ${carried.length ~/ 16} ms)',
    );
    return [...carried, ...recent];
  }

  Future<void> _onSmartTurnPolicyCommit() async {
    if (_smartTurnCommitInFlight) {
      return;
    }
    if (_isInBargeListenGrace()) {
      _log.info('[VAS] smart-turn commit deferred — barge listen grace active');
      _resetDeferredSmartTurnCommit(reason: 'barge_grace_commit');
      return;
    }
    _smartTurnCommitInFlight = true;
    try {
      // A null probability means no DNN verdict sealed this turn — the policy
      // hit its silence ceiling. Calling that "smart-turn" hides which path
      // fired and made the 2.4 s split stall look like a model decision.
      final sealedByProbe = _smartTurnPolicy?.lastProb != null;
      final reason = switch (_smartTurnPolicy?.lastCommitReason) {
        SmartTurnPolicy.reasonAdaptiveFloor => 'adaptive-floor',
        SmartTurnPolicy.reasonLexicalFloor => 'lexical-floor',
        _ => sealedByProbe ? 'smart-turn' : 'silence-ceiling',
      };
      await _finishUserTurnAfterEot(reason: reason);
    } finally {
      _smartTurnCommitInFlight = false;
    }
  }

  @override
  Future<void> _finishUserTurnAfterEot({
    required String reason,
    bool continueListening = false,
  }) async {
    if (_finishUserTurnInFlight) {
      return;
    }
    // Defense in depth: grace already holdOpens smart-turn / skips vad-silence
    // and pause-resume, but a raced commit must not seal a junk clip.
    if (SmartTurnLocalEndpointing.shouldResetDeferredCommitOnBargeGraceFinish(
      continueListening: continueListening,
      inBargeListenGrace: _isInBargeListenGrace(),
      reason: reason,
    )) {
      _log.info('[VAS] EOT suppressed during barge listen grace ($reason)');
      _resetDeferredSmartTurnCommit(reason: 'barge_grace_finish');
      return;
    }

    _finishUserTurnInFlight = true;
    try {
      await _finishUserTurnAfterEotBody(
        reason: reason,
        continueListening: continueListening,
      );
    } finally {
      _finishUserTurnInFlight = false;
    }
  }
}
