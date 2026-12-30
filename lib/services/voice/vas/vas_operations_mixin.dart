part of 'package:noa/services/voice_activity_service.dart';

mixin VasOperationsMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  // VasFormFillMixin
  void _cancelFormListen();
  void _maybeShowCapturingListeningHint({int delay = 400});
  void _returnToListeningAfterForm();
  // VasGlasslessMixin
  void _flushDeferredGlasslessMicRestart({required String reason});
  void _stopGlasslessMicLivenessWatchdog();
  // VasStandbyMixin
  Future<void> _ensureListeningAudioPipeline({BrilliantDevice? device});
  bool _isStandbyAadWwGraceActive();
  void _resetStandbyPrewakeBlePacketCount({required String reason});
  Future<void> _teardownBleAudioListener();
  // VasHaloSessionMixin
  Future<void> start(BrilliantDevice device);

  // ──────────────────────────────────────────────────────────────
  // Riverpod lifecycle
  // ──────────────────────────────────────────────────────────────

  VoiceActivityState buildVoiceActivityState() {
    VasSessionLoadHooks.onWakeWordReady = () async {
      markSessionPartialReady();
    };
    VasSessionLoadHooks.onSessionModelsReady = markSessionModelsReadyIfLoaded;
    VasModelLoadSequence.isNoteTakingActive = () =>
        ref.read(isNoteTakingActiveProvider);
    VasModelLoadSequence.isSpeakerEnrollmentActive = () =>
        ref.read(speakerEnrollmentGateProvider.notifier).isAwaitingUi;
    VasModelLoadSequence.isConversationOpen = () =>
        VlmCapturingIdlePolicy.isConversationOpen(
          phase: ref.read(conversationCoordinatorProvider),
          vasPhase: state.phase,
        );
    // The Listening… bubble belongs to conversing: every exit (timeout,
    // button, overlay, standby wake, Halo/glassless restart) ends it here
    // rather than relying on each path to clean up.
    listenSelf((previous, next) {
      if (previous?.phase == VoiceActivityPhase.conversing &&
          next.phase != VoiceActivityPhase.conversing) {
        _endConversingListeningBubble(reason: 'phase ${next.phase.name}');
      }
    });
    ref.onDispose(() {
      if (VasSessionLoadHooks.onWakeWordReady != null) {
        VasSessionLoadHooks.onWakeWordReady = null;
      }
      if (VasSessionLoadHooks.onSessionModelsReady != null) {
        VasSessionLoadHooks.onSessionModelsReady = null;
      }
      if (VasModelLoadSequence.isNoteTakingActive != null) {
        VasModelLoadSequence.isNoteTakingActive = null;
      }
      if (VasModelLoadSequence.isSpeakerEnrollmentActive != null) {
        VasModelLoadSequence.isSpeakerEnrollmentActive = null;
      }
      if (VasModelLoadSequence.isConversationOpen != null) {
        VasModelLoadSequence.isConversationOpen = null;
      }
    });

    // TTS may finish after the session-load early return / ready hook race —
    // flip phase to ready as soon as tier models are actually resident.
    ref.listen<ModelRegistryState>(modelRegistryProvider, (previous, next) {
      if (state.phase == VoiceActivityPhase.inactive ||
          state.phase == VoiceActivityPhase.loading) {
        markSessionModelsReadyIfLoaded();
      }
      final wasReady = previous?[ModelId.smartTurn]?.isReady ?? false;
      final nowReady = next[ModelId.smartTurn]?.isReady ?? false;
      if (!wasReady && nowReady) {
        unawaited(_syncHybridManualTurnsIfNeeded(reason: 'smart_turn_ready'));
      } else if (wasReady && !nowReady) {
        if (_shouldKeepHybridManualWhileSmartTurnReloads()) {
          _log.info(
            '[VAS] Smart Turn slot dropped mid-turn — keeping manual EOT '
            '(configured=$_hybridManualTurnsConfigured)',
          );
        } else {
          unawaited(
            _revertHybridManualTurnsIfNeeded(reason: 'smart_turn_not_ready'),
          );
        }
      }
    });

    ref.listen<ConversationPhase>(conversationCoordinatorProvider, (
      previous,
      next,
    ) {
      if (next == ConversationPhase.postResponse) {
        final fromUserSpeaking = previous == ConversationPhase.userSpeaking;
        // The fallback seal below owns the open turn; post-response must not
        // race it with a finish of its own.
        final sealsOpenTurn = fromUserSpeaking;
        _onPostResponseStart(sealsOpenTurn: sealsOpenTurn);
        // Coordinator fallback only flips phase — force local seal for open Listening….
        if (sealsOpenTurn) {
          unawaited(
            _finishUserTurnAfterEot(reason: 'coord-userSpeaking-fallback'),
          );
        }
      } else if (next == ConversationPhase.timedOut) {
        unawaited(_onSilenceTimedOut());
      } else if (next == ConversationPhase.agentSpeaking &&
          previous != ConversationPhase.agentSpeaking) {
        _awaitingAgentReply = false;
        _onAgentSpeakingStart();
      } else if (next == ConversationPhase.userSpeaking &&
          previous != ConversationPhase.userSpeaking) {
        // Keep hybrid turn-open clock — WW already opened the manual turn.
        final hybridOpenedAt = _hybridTurnOpenedAt;
        _hybridSilenceEotLatched = false;
        _resetSmartTurnEotState();
        _smartTurnPolicy?.reset();
        _smartTurnVoicedMs = 0;
        _smartTurnCommitInFlight = false;
        _hybridTurnOpenedAt = hybridOpenedAt;
        _localUserTurnOpenedAt = DateTime.now();
        _lastStrongSpeechAt = DateTime.now();
        _policyLastVoicedAt = null;
        _policySilenceStartedAt = null;
        try {
          ref
              .read(ttsAudioServiceProvider.notifier)
              .clearPreparedAgentResponse(reason: 'user_speaking');
        } catch (_) {}
      } else if (next == ConversationPhase.awaitingUserSpeech &&
          previous != ConversationPhase.awaitingUserSpeech) {
        if (previous == ConversationPhase.awaitingAgent) {
          _rearmHybridListeningTurn(reason: 'unanswered_commit');
        }
      }
    });

    ref.listen<bool>(sttAudioServiceProvider, (wasActive, isActive) {
      if (wasActive == true && isActive == false) {
        final coord = ref.read(conversationCoordinatorProvider);
        if (coord == ConversationPhase.userSpeaking) {
          final stt = ref.read(sttAudioServiceProvider.notifier);
          _awaitingAgentReply = stt.isFinishing || stt.lastFinishDispatchedText;
        }
      }
    });

    if (VasCapability.isSupported()) {
      // Observer only: encounter / chat overlay feed the overlay manager and
      // also read this service. A ref.listen here would make those reads a
      // Riverpod circular dependency, so subscribe via the container.
      final overlaySub = ref.container.listen<bool>(appOverlayManagerProvider, (
        wasActive,
        isNowActive,
      ) {
        if (wasActive == false && isNowActive == true) {
          _overlayEndDebounceTimer?.cancel();
          _overlayEndDebounceTimer = null;
          // New encounter starting — the previous forceReset cycle (if any)
          // is no longer relevant; clear the guard so this cycle is tracked fresh.
          _forceResetRanThisCycle = false;
          _log.info('[VAS] ▶ OVERLAY START (phase=${state.phase})');
          unawaited(_standbyCoordinator.exitStandbyForUserInteraction());
          _interruptConversingForOverlay();
        } else if (wasActive == true && isNowActive == false) {
          _overlayEndDebounceTimer?.cancel();
          _overlayEndDebounceTimer = Timer(_overlayEndDebounce, () async {
            _overlayEndDebounceTimer = null;

            final encounterStatus = ref
                .read(encounterControllerProvider)
                .status;
            final encounterStillActive =
                encounterStatus != EncounterStatus.idle;
            final genesisStillActive = ref
                .read(chatOverlayNotifierProvider)
                .showingQuestionnaire;
            final programStillActive = ref
                .read(simpleExecutionStateNotifierProvider)
                .isRunning;
            _log.info(
              '[VAS] ◀ OVERLAY END debounce: encounter=$encounterStatus '
              'genesis=$genesisStillActive program=$programStillActive',
            );
            if (encounterStillActive ||
                genesisStillActive ||
                programStillActive) {
              _log.info(
                '[VAS] AppOverlayManager: debounced false — overlays still '
                'active after 200 ms — skipping teardown',
              );
              return;
            }

            _log.info(
              '[VAS] ◀ OVERLAY END — phase=${state.phase} '
              'ttsFlag=$_ttsPlayedDuringOverlay suspended=$_inferSuspended',
            );
            if (_inferSuspended) {
              // Guard: if forceResetForOverlayEnd is actively reloading VAD/WW
              // (models still in loading state), do NOT clear _inferSuspended here.
              // forceResetForOverlayEnd manages the gate itself and will clear it
              // when the reload completes. Clearing it early causes audio to hit
              // the WW model while it is mid-reload (~280ms cycle), corrupting scores.
              final registry = ref.read(modelRegistryProvider);
              final vadLoading = registry[ModelId.vad]?.isLoading ?? false;
              final wwLoading = registry[ModelId.wakeWord]?.isLoading ?? false;
              if (vadLoading || wwLoading) {
                _log.info(
                  '[VAS] Model reload in progress — skipping suspend clear',
                );
              } else {
                _log.info('[VAS] Clearing stale _inferSuspended');
                _inferSuspended = false;
                _inferSuspendedForTts = false;
              }
            }

            final encounterFinal = ref.read(encounterControllerProvider).status;
            if (_formCompleter != null) {
              if (encounterFinal != EncounterStatus.idle) {
                _log.info('[VAS] Encounter still active — keeping form-fill');
                return;
              }
              _log.info('[VAS] Cancelling stale form-fill on overlay clear');
              _cancelFormListen();
            }

            if (state.phase != VoiceActivityPhase.inactive &&
                state.phase != VoiceActivityPhase.loading &&
                state.phase != VoiceActivityPhase.error) {
              if (_ttsPlayedDuringOverlay) {
                _ttsPlayedDuringOverlay = false;
                _log.info('[VAS] TTS during overlay — forceResetForOverlayEnd');
                await forceResetForOverlayEnd();
              }
              await ensureCapturingListening(reason: 'overlay_end');
            }
          });
        }
      });
      ref.onDispose(overlaySub.close);

      // LK / mic / standby hooks call [scheduleCapturingListeningGuard] directly
      // — do not ref.listen(liveKitControllerProvider) here; that closes a
      // Riverpod cycle during [_runVasModelLoading] on first connect.
    }

    ref.onDispose(() {
      _overlayEndDebounceTimer?.cancel();
      _listeningGuardTimer?.cancel();
      _postOverlayMicWatchdogTimer?.cancel();
      _freeNoteTimer?.cancel();
      _stopGlasslessMicLivenessWatchdog();
      _tearDownMicPipeline();
    });
    return const VoiceActivityState();
  }

  /// True when VAD/WW inference is software-gated (TTS, overlay, standby, etc.).
  bool get isInferenceSuspended => _inferSuspended;

  /// True when LC3 decode is paused for device standby (BLE tap may still run).
  bool get isDeviceStandbyPaused => _deviceStandbyActive;

  /// True while post-TTS echo deaf / RMS hangover is active (mic follow-up gated).
  bool get isPostTtsEchoDeaf {
    if (_postResponseDeafFrames > 0) {
      return true;
    }
    final until = _postTtsRmsHangoverUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  /// Schedules [ensureCapturingListening] after a short debounce (coalesces races).
  void scheduleCapturingListeningGuard({required String reason}) {
    if (!VasCapability.isSupported()) {
      return;
    }
    if (isDeviceModeSwitchInProgress()) {
      _log.fine('[VAS] skipping listening guard — mode switch ($reason)');
      return;
    }
    _listeningGuardTimer?.cancel();
    _listeningGuardTimer = Timer(_listeningGuardDebounce, () {
      _listeningGuardTimer = null;
      if (!ref.mounted) {
        return;
      }
      unawaited(ensureCapturingListening(reason: reason));
    });
  }

  /// Cancels a pending [scheduleCapturingListeningGuard] (e.g. LiveKit reconnect).
  void cancelCapturingListeningGuard() {
    _listeningGuardTimer?.cancel();
    _listeningGuardTimer = null;
  }

  /// Restores wake-word listening whenever LiveKit is in [SessionPhase.capturing].
  ///
  /// Safe after overlays, standby, TTS, encounter exit, and transient suspends.
  /// Does not run during intentional standby or when the room is disconnected.
  @override
  Future<void> ensureCapturingListening({required String reason}) async {
    if (_pipelineHalted || !VasCapability.isSupported()) {
      return;
    }
    if (isDeviceModeSwitchInProgress()) {
      return;
    }

    final lk = ref.read(liveKitControllerProvider);
    if (lk.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    if (lk.sessionPhase == SessionPhase.initializing ||
        lk.sessionPhase == SessionPhase.joining) {
      return;
    }

    final device = lk.device;
    final glassless = ref.read(glasslessModeNotifierProvider);

    if (device == null) {
      if (!glassless) {
        return;
      }
      if (lk.sessionPhase != SessionPhase.capturing &&
          lk.sessionPhase != SessionPhase.conversing) {
        return;
      }
      await _ensureGlasslessListening(reason: reason);
      return;
    }

    if (lk.sessionPhase != SessionPhase.capturing) {
      return;
    }
    if (ref.read(appOverlayManagerProvider)) {
      return;
    }

    // Local device standby flags only — avoid reading [standbyCoordinatorProvider]
    // here (BluetoothController listens to VAS and creates a Riverpod cycle).
    if (_isStandbyActiveBlockingListening()) {
      return;
    }

    _log.info(
      '[VAS] ensureCapturingListening ($reason) '
      'phase=${state.phase} suspended=$_inferSuspended standby=$_deviceStandbyActive',
    );

    if (_deviceStandbyActive || _deviceStandbyConfirmed) {
      _log.warning(
        '[VAS] Clearing stale standby flags during ensureCapturingListening',
      );
      _setDeviceStandbyActive(false);
      _deviceStandbyConfirmed = false;
      _standbyPrewakeDecode = false;
      _deviceMicRestartedWhileStandby = false;
      _standbyAadWakeImminent = false;
      _standbyWakePassthrough = false;
      _standbyPrewakeSetupFuture = null;
      _standbyAudioPending.clear();
    }

    if (!state.isActive) {
      await start(device);
      return;
    }

    await _armWakeWordListeningAfterResume();

    await _ensureListeningAudioPipeline(device: device);

    if (state.phase == VoiceActivityPhase.listening) {
      _deferStandbyEnsureSilenceClockArmed();
      _maybeShowCapturingListeningHint(delay: 400);
    }
  }

  bool _isStandbyActiveBlockingListening() {
    return _deviceStandbyActive || _deviceStandbyConfirmed;
  }

  /// Standby gate for listening paths — local device flags only.
  bool _standbyBlocksListening() {
    return _isStandbyActiveBlockingListening();
  }

  /// [ref.container.read] avoids registering a Riverpod dependency on standby
  /// (StandbyCoordinator → BluetoothController → VoiceActivityService cycle).
  StandbyCoordinator get _standbyCoordinator =>
      ref.container.read(standbyCoordinatorProvider.notifier);

  @override
  void _deferStandbyEvaluateVoiceIdleSilence() {
    _standbyCoordinator.evaluateVoiceIdleSilence();
  }

  @override
  void _deferStandbyRecordSpeechActivity({bool confirmedSpeech = false}) {
    _standbyCoordinator.recordSpeechActivity(confirmedSpeech: confirmedSpeech);
  }

  @override
  void _deferStandbyOnListeningStarted() {
    _standbyCoordinator.onListeningStarted();
  }

  @override
  void _deferStandbyOnListeningStopped() {
    _standbyCoordinator.onListeningStopped();
  }

  void _deferStandbyEnsureSilenceClockArmed() {
    _standbyCoordinator.ensureSilenceClockArmed();
  }

  Future<void> _ensureGlasslessListening({required String reason}) async {
    if (ref.read(appOverlayManagerProvider)) {
      return;
    }
    if (_standbyBlocksListening()) {
      return;
    }

    _log.info(
      '[VAS] ensureGlasslessListening ($reason) '
      'phase=${state.phase} suspended=$_inferSuspended',
    );

    await _armWakeWordListeningAfterResume();

    if (state.phase == VoiceActivityPhase.listening) {
      _deferStandbyEnsureSilenceClockArmed();
      _maybeShowCapturingListeningHint(delay: 400);
    }
  }

  Future<void> _armWakeWordListeningAfterResume() async {
    if (_inferSuspended) {
      resumeInference(force: true);
    }

    final coordPhase = ref.read(conversationCoordinatorProvider);

    // Post-response / follow-up: coordinator still owns the turn — do not tear
    // down conversing or call notifyConversationEnded (mic-gate race fix).
    if (coordPhase != ConversationPhase.idle &&
        coordPhase != ConversationPhase.timedOut) {
      // Phone: this runs ~300 ms after every "Playback done" (resume_inference)
      // and wiped the post-TTS echo guard just armed for this postResponse —
      // echo tail then opened turns with deafLeft=0. Keep the guard there.
      final keepPhoneEchoGuard =
          _isGlasslessVasSession &&
          coordPhase == ConversationPhase.postResponse;
      if (state.phase == VoiceActivityPhase.conversing && !keepPhoneEchoGuard) {
        _clearPostTtsEchoGuard();
      }
      return;
    }

    if (state.phase == VoiceActivityPhase.conversing &&
        _formCompleter == null) {
      if (_awaitingAgentReply) {
        _log.fine('[VAS] conversing + idle awaiting agent — holding WW re-arm');
        return;
      }
      final lkFrame = ref.read(liveKitControllerProvider).sessionPhase;
      _transitionToListening(toggleLK: lkFrame == SessionPhase.conversing);
    } else if (state.phase != VoiceActivityPhase.listening &&
        state.phase != VoiceActivityPhase.loading) {
      _transitionToListening(toggleLK: false);
    } else if (state.phase == VoiceActivityPhase.listening) {
      _inWakeWordPhase = true;
      final graceScoring =
          _speechOnsetConfirmed && _isStandbyAadWwGraceActive();
      if (!graceScoring) {
        _vadNeedsReset = true;
      }
    }
  }

  // ──────────────────────────────────────────────────────────────
  // Public API
  // ──────────────────────────────────────────────────────────────

  /// Re-wire Halo BLE + LC3 when LiveKit joins while VAS is already active.
  ///
  /// Avoids [stop] and model reload; LiveKit subscribes to the shared LC3
  /// decoder in [_LiveKitAudioHandler._startAudioStreaming].
  Future<void> reattachMicForLiveKit(BrilliantDevice device) async {
    if (!state.isActive) {
      await start(device);
      return;
    }

    _log.info(
      '[VAS] reattachMicForLiveKit phase=${state.phase} '
      'lc3Sub=${_lc3DecoderSub != null} bleSub=${_audioSub != null}',
    );

    await _ensureListeningAudioPipeline(device: device);
    await ref.read(aecBridgeServiceProvider.notifier).setHaloMicSession(true);
    ref.read(displayControllerProvider.notifier).setHaloMicStreaming(true);
  }

  /// Pre-load VAD and WakeWord models. Idempotent — safe to call multiple times.
  ///
  /// When the BLE path has already started a load (`phase == loading`), this
  /// Joins post-login resident session load when running; otherwise loads VAD+WW.
  Future<void> preloadModels() async {
    if (state.phase == VoiceActivityPhase.ready) {
      return;
    }

    final inFlight = _preloadModelsFuture;
    if (inFlight != null) {
      _log.fine('[VAS] preloadModels: awaiting in-flight preload');
      await inFlight;
      return;
    }

    if (state.phase == VoiceActivityPhase.loading) {
      _log.fine(
        '[VAS] preloadModels: phase=loading — polling for head-start preload',
      );
      await _waitForPreloadPhaseToFinish();
      return;
    }

    if (state.phase != VoiceActivityPhase.inactive &&
        state.phase != VoiceActivityPhase.error) {
      _log.fine(
        '[VAS] preloadModels: skip startup load (phase=${state.phase.name})',
      );
      return;
    }

    final fut = _runPreloadModels();
    _preloadModelsFuture = fut;
    try {
      await fut;
    } finally {
      if (identical(_preloadModelsFuture, fut)) {
        _preloadModelsFuture = null;
      }
    }
  }

  /// After VAD + wake word resident load — progressive listen before STT/TTS.
  void markSessionPartialReady() {
    final registry = ref.read(modelRegistryProvider);
    final vadReady = registry[ModelId.vad]?.isReady ?? false;
    final wwReady = registry[ModelId.wakeWord]?.isReady ?? false;
    if (!vadReady || !wwReady) {
      return;
    }
    if (state.phase == VoiceActivityPhase.inactive ||
        state.phase == VoiceActivityPhase.loading) {
      state = state.copyWith(
        phase: VoiceActivityPhase.loading,
        clearError: true,
      );
      _log.info('[VAS] Session partial (VAD+WW) — STT/TTS still loading');
    }
  }

  /// Marks VAS ready when tier-required session models finished loading.
  void markSessionModelsReadyIfLoaded() {
    final registry = ref.read(modelRegistryProvider);
    if (!areVasSessionModelsReady(registry)) {
      return;
    }
    if (state.phase == VoiceActivityPhase.inactive ||
        state.phase == VoiceActivityPhase.loading) {
      state = state.copyWith(
        phase: VoiceActivityPhase.ready,
        clearError: true,
        loadProgress: 1.0,
        loadingModel: '',
      );
      _log.info('[VAS] Session models resident — phase ready');
    }
  }

  Future<void> _runPreloadModels() async {
    final sessionCoordinator = ref.read(vasSessionModelCoordinatorProvider);
    sessionCoordinator.startSessionLoadIfNeeded();
    await sessionCoordinator.awaitSessionLoad();

    if (areVasSessionModelsReady(ref.read(modelRegistryProvider))) {
      markSessionModelsReadyIfLoaded();
      return;
    }

    _log.info('[VAS] Pre-loading models via ModelRegistry...');
    state = state.copyWith(
      phase: VoiceActivityPhase.loading,
      clearError: true,
      loadProgress: 0.0,
      loadingModel: '',
    );

    try {
      await ref.read(modelRegistryProvider.notifier).ensureAllReady([
        ModelId.vad,
        ModelId.wakeWord,
      ]);
    } catch (e) {
      _log.warning('[VAS] Model load failed: $e');
      state = state.copyWith(
        phase: VoiceActivityPhase.error,
        errorMessage: 'Model load failed: $e',
      );
      return;
    }

    state = state.copyWith(phase: VoiceActivityPhase.ready);
    _log.info('[VAS] Models loaded successfully and ready.');
  }

  Future<void> _waitForPreloadPhaseToFinish() async {
    const poll = Duration(milliseconds: 100);
    final deadline = DateTime.now().add(const Duration(minutes: 3));
    while (state.phase == VoiceActivityPhase.loading) {
      if (DateTime.now().isAfter(deadline)) {
        _log.warning(
          '[VAS] preloadModels: join poll timed out after 3m — phase still loading',
        );
        return;
      }
      await Future.delayed(poll);
    }
  }

  /// Hard-reset the listening pipeline to a clean state.
  Future<void> resetListeningPipeline() async {
    if (!state.isActive) {
      _log.info('[VAS] resetListeningPipeline: VAS not active — skipping');
      return;
    }
    _log.info(
      '[VAS] resetListeningPipeline: cold-starting VAD+WW for listening',
    );
    _cancelFormListen();
    _inferSuspended = false;
    _inferSuspendedForTts = false;
    _transitionToListening(toggleLK: false);
    await ensureCapturingListening(reason: 'reset_listening_pipeline');
  }

  /// Suspend VAD/WW inference (software gate — models stay registered).
  ///
  /// Call before TTS playback so VAD/WW do not race TTS inference.
  /// Call [resumeInference] when TTS playback ends.
  void suspendInference({bool isTts = false}) {
    if (isTts && VasCapability.isSupported()) {
      final overlayActive = ref.read(appOverlayManagerProvider);
      if (overlayActive) {
        _ttsPlayedDuringOverlay = true;
        _log.info('[VAS] TTS starting during overlay — ANE flush armed');
      } else {
        _log.fine('[VAS] TTS starting outside overlay — no flush needed');
      }
    }
    _inferSuspended = true;
    _inferSuspendedForTts = isTts;
    _log.info('[VAS] Inference suspended (TTS playback guard, tts=$isTts)');

    // Pause the onset countdown while the mic is muted for TTS.
    if (_formCompleter != null &&
        !_formSpeechStarted &&
        _formOnsetTimeoutTimer != null) {
      // Record how much time is left and cancel the running timer.
      // resumeInference() will restore a fresh timer with this remaining budget.
      final elapsed = DateTime.now().difference(_formOnsetStartedAt!);
      final remaining = _formOnsetTimeout - elapsed;
      _formOnsetRemaining = remaining > Duration.zero
          ? remaining
          : const Duration(seconds: 1);
      _formOnsetTimeoutTimer?.cancel();
      _formOnsetTimeoutTimer = null;
      _log.info(
        '[VAS] Form-fill onset timer PAUSED '
        '(${_formOnsetRemaining!.inMilliseconds} ms remaining)',
      );
    }
  }

  @override
  void resumeInference({
    bool afterTts = false,
    bool preserveRecentAudio = false,
    bool preserveWwBuffer = false,
    bool force = false,
  }) {
    // A live text step (Teleprompter, Live Captions) listens by itself and
    // paused wake word / voice detection; the end of a Noa reply must not
    // turn them back on mid-run. The step's own stop resumes with [force].
    if (!force && _inferSuspended && ref.read(haloTextHoldProvider)) {
      _log.info('[VAS] resumeInference skipped — live text step listening');
      return;
    }
    if (!_inferSuspended) {
      if (force) {
        scheduleCapturingListeningGuard(reason: 'resume_inference_force');
        return;
      } else if (afterTts) {
        if (_forceResetRanThisCycle) {
          _log.info(
            '[VAS] resumeInference: stale TTS callback — forceReset already ran',
          );
        } else {
          _log.info('[VAS] resumeInference: pipeline live, TTS noted');
        }
        _flushDeferredGlasslessMicRestart(reason: 'resume_after_tts');
        if (!isDeviceModeSwitchInProgress()) {
          scheduleCapturingListeningGuard(reason: 'resume_after_tts');
        }
        return;
      } else {
        _log.info('[VAS] resumeInference: pipeline already live — skipping');
        return;
      }
    }

    if (_formCompleter != null) {
      // Always reset VAD RNN — TTS biases it regardless of form state.
      _vadNeedsReset = true;

      if (_formOpenEnded && !_formSpeechStarted) {
        // Open-ended (Story Mode): no onset deadline to restore.
        _log.info('[VAS] Inference resumed (form-fill open-ended, RNN reset)');
      } else if (!_formSpeechStarted) {
        // Restart the onset timer. If suspendInference() paused it, use the
        // saved remaining duration; otherwise use the full onset window.
        final duration = _formOnsetRemaining ?? _formOnsetTimeout;
        _formOnsetRemaining = null;
        _formOnsetStartedAt = DateTime.now();
        _formOnsetTimeoutTimer?.cancel();
        _formOnsetTimeoutTimer = Timer(duration, () {
          if (_formSpeechStarted) {
            return; // Onset fired — inactivity timer owns deadline now.
          }
          _log.info('[VAS] Form-fill: onset timeout — user did not speak');
          final fc = _formCompleter;
          _formCompleter = null;
          _formSpeechStarted = false;
          _formInactivityTimer?.cancel();
          _formInactivityTimer = null;
          ref.read(sttAudioServiceProvider.notifier).cancel();
          _returnToListeningAfterForm();
          if (fc != null && !fc.isCompleted) {
            fc.complete(null);
          }
        });
        _log.info(
          '[VAS] Inference resumed (form-fill: onset timer ${duration.inMilliseconds}ms)',
        );
      } else {
        _log.info('[VAS] Inference resumed (form-fill active, RNN reset)');
      }
    } else {
      _vadBuffer.clear();
      if (!preserveWwBuffer) {
        _wwBuffer.clear();
      }
      if (!preserveRecentAudio) {
        _recentAudio.clear();
      }
      _speechFrameCount = 0;
      _onsetGapFrames = 0;
      _silenceFrameCount = 0;

      if (afterTts) {
        _postTransitionSilenceFrames = _postTransitionFastResetFrames;
        _log.info('[VAS] Inference resumed — fast-reset armed (post-TTS)');
      } else {
        _log.info('[VAS] Inference resumed — RNN states preserved');
      }
    }
    _inferSuspended = false;
    _inferSuspendedForTts = false;

    // After flags clear — otherwise checkGlasslessMicLiveness no-ops on
    // _inferSuspendedForTts and mic stays paused until the 6–10s watchdog.
    if (afterTts) {
      _flushDeferredGlasslessMicRestart(reason: 'resume_after_tts');
    }

    if (afterTts || force) {
      scheduleCapturingListeningGuard(reason: 'resume_inference');
    }
  }

  /// Resume VAD/WW after device standby wake (grace threshold + RNN reset).
  void resumeAfterStandby({
    bool preservePrewakeAudio = false,
    bool preserveWwRnnState = false,
  }) {
    _postStandbyWwGraceUntil = DateTime.now().add(const Duration(seconds: 15));
    _vadNeedsReset = true;
    _resetWakeWordThresholdState();
    resumeInference(
      preserveRecentAudio: preservePrewakeAudio,
      preserveWwBuffer: preserveWwRnnState,
      force: true,
    );
    _log.info(
      '[VAS] resumeAfterStandby '
      '(WW grace threshold=${_standbyGraceWakeWordThreshold()} for 15s, '
      'preservePrewake=$preservePrewakeAudio)',
    );
  }

  /// Grace WW threshold after standby wake (clipped audio scores lower).
  @override
  double _standbyGraceWakeWordThreshold() {
    return math.min(
      _idleWakeWordThreshold(),
      StandbyConfig.postStandbyWwGraceThreshold,
    );
  }

  /// Pause LC3 decode during device standby; keep BLE tap for early wake audio.
  // ── Overlay mic recovery ─────────────────────────────────────

  Future<void> forceResetForOverlayEnd() async {
    _log.info(
      '[VAS] forceResetForOverlayEnd — cancelling form-fill, resetting RNN state (no model reload)',
    );
    // Cancel any in-flight form-fill session cleanly.
    _cancelFormListen();
    // Suspend inference while we clear buffers so _runVadAndTurnTracking skips any
    // in-flight chunks.
    _inferSuspended = true;
    // Full buffer reset.
    _vadBuffer.clear();
    _wwBuffer.clear();
    _recentAudio.clear();
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _setSpeechOnsetConfirmed(false);
    _clearPostTtsEchoGuard();
    _inWakeWordPhase = false;
    _wwStartedAt = null;
    await (_processingFuture ?? Future<void>.value());

    _vadNeedsReset = false;
    _wwNeedsReset = false;
    _postTransitionSilenceFrames = _postTransitionFastResetFrames;
    _inWakeWordPhase = true;
    _inferSuspended = false;
    _inferSuspendedForTts = false;
    _ttsPlayedDuringOverlay = false;
    _forceResetRanThisCycle = true;
    state = state.copyWith(phase: VoiceActivityPhase.listening);
    try {
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyConversationEnded();
    } catch (_) {}
    _deferStandbyOnListeningStarted();
    _log.info(
      '[VAS] forceResetForOverlayEnd complete — listening (deferred RNN reset)',
    );
  }

  /// Start listening for the wake word.
  /// Awaits model loading if not yet complete.
  // ──────────────────────────────────────────────────────────────
  // Coordinator phase handlers
  // ──────────────────────────────────────────────────────────────

  /// Records utterance length so [_onPostResponseStart] can scale the speaker
  /// echo guard (phone TTS + Halo mic bleed).
  void noteLastTtsPlaybackDuration(int durationMs) {
    _lastTtsPlaybackMs = durationMs.clamp(0, 120000);
  }

  @override
  void _clearPostTtsEchoGuard() {
    _postResponseDeafFrames = 0;
    _postTtsRmsHangoverUntil = null;
    _postResponseSpeechFrames = 0;
    _postResponseDeafSpeechFrames = 0;
    _agentSpeakingWallClockStart = null;
  }

  int _postResponseDeafFramesForRoute() {
    // Phone mode on either mic path (record plugin or native VP engine).
    if (_isGlasslessVasSession && _isPhoneSpeakerOutputRoute()) {
      return (_phoneModePostTtsDeafMs / _vadFrameMs).ceil();
    }
    if (_isPhoneSpeakerOutputRoute()) {
      final scaledMs =
          (_speakerPostTtsDeafBaseMs +
                  _lastTtsPlaybackMs * _speakerPostTtsDeafScale)
              .round()
              .clamp(_speakerPostTtsDeafMinMs, _speakerPostTtsDeafMaxMs);
      return (scaledMs / _vadFrameMs).ceil();
    }
    if (_isHaloBleOutputRoute()) {
      final scaledMs =
          (_haloPostTtsDeafBaseMs + _lastTtsPlaybackMs * _haloPostTtsDeafScale)
              .round()
              .clamp(_haloPostTtsDeafMinMs, _haloPostTtsDeafMaxMs);
      return (scaledMs / _vadFrameMs).ceil();
    }
    return _agentFinishDeafFramesDefault;
  }

  /// Called when coordinator enters [ConversationPhase.postResponse].
  /// Resets audio pipeline state and arms the deaf window.
  ///
  /// [sealsOpenTurn] is true when the caller finishes the open user turn
  /// itself; this handler then leaves the capture alone instead of sealing or
  /// cancelling it.
  void _onPostResponseStart({bool sealsOpenTurn = false}) {
    _postResponseEarlyArmed = false;
    _postResponseEarlyArmSilenceFrames = 0;
    if (state.phase != VoiceActivityPhase.conversing) {
      return;
    }
    // Stop-then-verify already hard-stopped TTS and reset agentSpeaking —
    // that transition lands here. Do not wipe the quiet-mic SID gather.
    if (_stopThenVerifyActive) {
      // Phone: TTS ended on its own mid-gather — nothing is left to barge
      // into, and the gather is mostly speaker echo. Drop it and arm the
      // normal post-TTS guard below instead of skipping it.
      final ttsEndedMidGather =
          _isGlasslessVasSession && !_stopThenVerifyHardStopping;
      if (!ttsEndedMidGather) {
        _agentSpeakingWallClockStart = null;
        _log.info(
          '[VAS] Post-response during stop-then-verify — preserving SID gather',
        );
        return;
      }
      _log.info(
        '[VAS] Post-response: TTS ended during barge verify — '
        'dropping verify, arming echo guard',
      );
    }
    _cancelStopThenVerify(discard: true);
    _cancelSoftBargeDuck(restore: true);
    _adaptiveRmsStepGate.reset();
    _log.info('[VAS] Post-response: resetting buffers and deaf window');
    if (ref.read(sttAudioServiceProvider)) {
      // A verified barge opened this capture, so Whisper is holding the user's
      // own words — cancelling here loses the turn ("Would you please tell me
      // who?" in the field). Seal it instead, unless the caller already does.
      final stt = ref.read(sttAudioServiceProvider.notifier);
      final hasText = _liveTextIsTrustedSpeech(stt);
      if (!sealsOpenTurn && !stt.isFinishing && hasText) {
        _log.info('[VAS] Post-response — Whisper has text, sending the turn');
        unawaited(
          stt.finishTranscribeAndSend(allowTimeoutRecovery: true).then((_) {
            if (!ref.mounted || stt.lastFinishDispatchedText) {
              return;
            }
            _log.info('[VAS] Post-response — nothing dispatched, closing turn');
            ref
                .read(voiceTurnLatencyTrackerProvider.notifier)
                .abandonUndispatchedTurn(reason: 'post_response_stt_cancel');
          }),
        );
      } else if (!sealsOpenTurn) {
        stt.cancel();
        ref
            .read(voiceTurnLatencyTrackerProvider.notifier)
            .abandonUndispatchedTurn(reason: 'post_response_stt_cancel');
      }
    }
    _inWakeWordPhase = false;
    _vadBuffer.clear();
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _setSpeechOnsetConfirmed(false);
    _wwBuffer.clear();
    _wwStartedAt = null;
    _postResponseSpeechFrames = 0;
    _postResponseDeafSpeechFrames = 0;
    // Drop TTS-era mic so STT cannot be seeded with the utterance tail.
    _recentAudio.clear();

    // Cloud/LiveKit often never calls [noteLastTtsPlaybackDuration]; use wall
    // clock so Halo deaf scales above the 1200ms floor (tts=0).
    final speakingStart = _agentSpeakingWallClockStart;
    if (_lastTtsPlaybackMs <= 0 && speakingStart != null) {
      final wallMs = DateTime.now().difference(speakingStart).inMilliseconds;
      noteLastTtsPlaybackDuration(wallMs);
      _log.info(
        '[VAS] Post-response: agent speaking duration ≈ ${wallMs}ms (wall clock)',
      );
    }
    _agentSpeakingWallClockStart = null;
    _postResponseStartedAt = DateTime.now();

    if (_formCompleter != null) {
      _log.info(
        '[VAS] Post-response: preserving VAD state (form-fill active), skipping deaf window',
      );
      _postResponseDeafFrames = 0;
      _postTtsRmsHangoverUntil = null;
    } else {
      _vadNeedsReset = true;
      _postResponseDeafFrames = _postResponseDeafFramesForRoute();
      final deafMs = _postResponseDeafFrames * _vadFrameMs;
      _postTtsRmsHangoverUntil = DateTime.now().add(
        Duration(milliseconds: deafMs + PipelineConfig.postTtsRmsHangoverMs),
      );
      if (_postResponseDeafFrames > _agentFinishDeafFramesDefault) {
        _log.info(
          '[VAS] Post-response: speaker echo guard '
          '${deafMs}ms '
          '(tts=${_lastTtsPlaybackMs}ms, '
          'rmsHangover=${PipelineConfig.postTtsRmsHangoverMs}ms)',
        );
      }
    }
  }

  /// Called when coordinator enters [ConversationPhase.timedOut].
  Future<void> _onSilenceTimedOut() async {
    if (_formCompleter != null) {
      _log.info('[VAS] timedOut during form-fill — resetting coordinator only');
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyConversationEnded();
      return;
    }
    try {
      if (ref.read(appOverlayManagerProvider)) {
        _log.info('[VAS] timedOut during overlay — resetting coordinator only');
        ref
            .read(conversationCoordinatorProvider.notifier)
            .notifyConversationEnded();
        return;
      }
    } catch (_) {}

    if (state.phase != VoiceActivityPhase.conversing) {
      final lk = ref.read(liveKitControllerProvider);
      final lkVoiceActive =
          lk.sessionPhase == SessionPhase.conversing &&
          (lk.isCaptureSessionActive || lk.isMicUplinkActive);
      // Cloud mic path only — never block VAS timedOut / reset handling.
      if (lkVoiceActive && !VasCapability.isSupported()) {
        _log.info(
          '[VAS] timedOut during active LK conversing — '
          'deferring coordinator reset (cloud STT follow-up)',
        );
        return;
      }
      _log.info(
        '[VAS] timedOut received but VAS is ${state.phase.name} — resetting coordinator only',
      );
      ref.read(conversationCoordinatorProvider.notifier).reset();
      return;
    }
    _log.info(
      '[VAS] Silence timed out — cancelling pending STT and returning to WW listening',
    );
    if (_inferSuspended) {
      resumeInference(force: true);
    }
    if (ref.read(conversationCoordinatorProvider.notifier).endedByGoodbye) {
      unawaited(_clearHybridSpeechAfterGoodbye());
    }

    // One-breath wake ("Hey Noa, how are you?"): the VAD never promotes
    // userSpeaking, so this 10 s guard fires while Whisper already holds the
    // question. Send it instead of throwing the turn away.
    final sttNotifier = ref.read(sttAudioServiceProvider.notifier);
    if (ref.read(sttAudioServiceProvider) &&
        !sttNotifier.isFinishing &&
        _liveTextIsTrustedSpeech(sttNotifier)) {
      _log.info('[VAS] Silence timeout — Whisper has text, sending the turn');
      await sttNotifier.finishTranscribeAndSend(allowTimeoutRecovery: true);
      if (!ref.mounted) {
        return;
      }
      if (sttNotifier.lastFinishDispatchedText) {
        return;
      }
      _log.info('[VAS] Silence timeout — nothing dispatched, closing turn');
    }

    if (ref.read(sttAudioServiceProvider)) {
      ref.read(sttAudioServiceProvider.notifier).cancel();
    }
    // Timed out before anything was sent: close the turn even when STT had
    // already stopped, or the next utterance inherits its start time.
    ref
        .read(voiceTurnLatencyTrackerProvider.notifier)
        .abandonUndispatchedTurn(reason: 'silence_timeout');
    if (!ref.mounted) {
      return;
    }

    if (state.phase == VoiceActivityPhase.conversing) {
      final lkFrame = ref.read(liveKitControllerProvider).sessionPhase;
      _transitionToListening(toggleLK: lkFrame == SessionPhase.conversing);
    }

    ref.read(conversationCoordinatorProvider.notifier).reset();
    _awaitingAgentReply = false;
  }

  // ──────────────────────────────────────────────────────────────
  // Cleanup
  // ──────────────────────────────────────────────────────────────

  Future<void> _tearDownMicPipeline({bool unloadModels = true}) async {
    _cancelFormListen();
    _aadWwArmPcmTimer?.cancel();
    _aadWwArmPcmTimer = null;
    _cancelStopThenVerify(discard: true);
    _cancelSoftBargeDuck(restore: false);

    await _teardownBleAudioListener();
    await _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    _setDeviceStandbyActive(false);
    _deviceStandbyConfirmed = false;
    _standbyPrewakeDecode = false;
    _deviceMicRestartedWhileStandby = false;
    _standbyAadWakeImminent = false;
    _standbyWakePassthrough = false;
    _resetStandbyPrewakeBlePacketCount(reason: 'cleanup');
    _standbyPrewakeSetupFuture = null;
    _standbyAudioPending.clear();
    if (kMicUsesLc3) {
      ref.read(lc3DecoderNotifierProvider.notifier).disposeDecoder();
    }

    // Await any in-flight processing before invalidating models.
    await (_processingFuture ?? Future.value());
    _processingFuture = null;

    // Best-effort: leave agent on automatic if we had sticky manual.
    await _revertHybridManualTurnsIfNeeded(reason: 'vas_cleanup');

    final registry = ref.read(modelRegistryProvider.notifier);
    if (unloadModels) {
      await registry.stopAndResetModel(ModelId.vad);
      await registry.stopAndResetModel(ModelId.wakeWord);
    }

    _resetTurnState();
  }

  void _resetTurnState({bool clearHybridProtocol = true}) {
    _vadBuffer.clear();
    _wwBuffer.clear();
    _recentAudio.clear();
    _speechFrameCount = 0;
    _silenceFrameCount = 0;
    _idleSilenceFrameCount = 0;
    _vadNeedsReset = true;
    _clearPostTtsEchoGuard();
    _inWakeWordPhase = false;
    _wwSamplesToDiscard = 0;
    _wwStartedAt = null;
    _setSpeechOnsetConfirmed(false);
    _pipelineHalted = false;
    _resetBargeInState();
    _resetWakeWordThresholdState();
    _wwConsecutiveAboveThreshold = 0;
    _speakerCheckInFlight = false;
    _wwNeedsReset = false;
    if (clearHybridProtocol) {
      _hybridTurnOpen = false;
      _pendingHybridTurnSeq = null;
      _hybridManualTurnsConfigured = false;
    }
    _hybridSilenceEotLatched = false;
    _finishUserTurnInFlight = false;
    _resetSmartTurnEotState();
  }
}

class _GlasslessResumeObserver with WidgetsBindingObserver {
  _GlasslessResumeObserver(this._onResumed);

  final void Function() _onResumed;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _onResumed();
    }
  }
}
