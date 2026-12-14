part of 'package:noa/services/voice_activity_service.dart';

/// Glassless / phone-mic session (S6): phone recorder start/stop, mic-liveness watchdog, and resume observer.
mixin VasGlasslessMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  bool _isStandbyActiveBlockingListening();
  void _onMicPcmChunk(Uint8List bytes);
  void _resetTurnState({bool clearHybridProtocol = true});
  Future<void> preloadModels();

  // ── Glassless (phone mic) ─────────────────────────────────────

  Future<void> startGlassless(
    Stream<Uint8List> phoneMicStream, {
    bool resumeConversing = false,
  }) async {
    _sessionMode = ref.read(voiceSessionModeProvider);
    _log.info(
      '[VAS][GLASSLESS] Starting — routing phone mic through VAD pipeline',
    );
    _resetTurnState();

    // Ensure models are ready before subscribing.
    if (state.phase == VoiceActivityPhase.inactive ||
        state.phase == VoiceActivityPhase.error) {
      await preloadModels();
    }
    while (state.phase == VoiceActivityPhase.loading) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    if (state.phase == VoiceActivityPhase.error) {
      _log.warning('[VAS][GLASSLESS] Cannot start — models failed to load');
      return;
    }

    // Enter listening BEFORE subscribing — chunks arriving while phase is
    // still [ready] are dropped in [_onMicPcmChunk].
    if (resumeConversing) {
      _inWakeWordPhase = false;
      _postTransitionSilenceFrames = 0;
      state = state.copyWith(phase: VoiceActivityPhase.conversing);
    } else {
      _inWakeWordPhase = true;
      _postTransitionSilenceFrames = _postTransitionFastResetFrames;
      state = state.copyWith(phase: VoiceActivityPhase.listening);
    }
    // Glassless phone mic — OS builtin AEC (not firmware Halo path).
    await ref.read(aecBridgeServiceProvider.notifier).setHaloMicSession(false);
    if (!resumeConversing) {
      _deferStandbyOnListeningStarted();
    }

    // Cancel any prior subscription (hot-reload safety).
    await _audioSub?.cancel();
    _audioSub = phoneMicStream.listen(
      (bytes) {
        // Liveness heartbeat before any gating — measures the raw recorder.
        _lastGlasslessChunkAt = DateTime.now();
        _onMicPcmChunk(bytes); // reuse the exact same processing path as Halo
      },
      onError: (Object e) =>
          _log.warning('[VAS][GLASSLESS] Mic stream error: $e'),
      onDone: () => _log.info('[VAS][GLASSLESS] Mic stream closed'),
    );

    _glasslessStreaming = true;
    _glasslessMicRestartDeferred = false;
    _lastGlasslessChunkAt = DateTime.now();
    _startGlasslessMicLivenessWatchdog();

    _log.info(
      resumeConversing
          ? '[VAS][GLASSLESS] Phone mic resumed in conversing mode'
          : '[VAS][GLASSLESS] Listening for wake word via phone mic '
                '(post-load fast-reset armed, liveness watchdog on)',
    );
  }

  /// Stop the glassless phone-mic subscription without clearing model state.
  ///
  /// Safety guard: only acts when [_rxAudio] is null (glassless mode).
  /// [_rxAudio] is set exclusively by [start(device)] — it is always null
  /// in a glassless session. This ensures this method is a hard no-op if
  /// accidentally called while a real Halo session is active.
  Future<void> stopGlassless() async {
    // _rxAudio != null means start(device) owns the audio subscription.
    // Never touch it from the glassless path.
    if (_rxAudio != null) {
      _log.warning(
        '[VAS][GLASSLESS] stopGlassless() called while Halo session active — ignored',
      );
      return;
    }
    _log.info('[VAS][GLASSLESS] Stopping phone mic subscription');
    _glasslessStreaming = false;
    _glasslessMicRestartGate.cancel();
    _stopGlasslessMicLivenessWatchdog();
    await _audioSub?.cancel();
    _audioSub = null;
    // Phone→Halo clears glassless before stopGlassless — only then seal/revert
    // (mic restart also calls stopGlassless; must not race configure_turns).
    final leavingPhoneMode = !ref.read(glasslessModeNotifierProvider);
    final shouldTeardownHybrid =
        leavingPhoneMode &&
        (HybridManualTurnAuthority.mustRevertManualOnSessionTeardown(
              mode: ref.read(voiceSessionModeProvider),
              manualConfigured: _hybridManualTurnsConfigured,
            ) ||
            _hybridTurnOpen);
    if (shouldTeardownHybrid) {
      try {
        await _sealOrCancelHybridManualTurn(reason: 'stop_glassless');
        await _revertHybridManualTurnsIfNeeded(reason: 'stop_glassless');
      } catch (e, st) {
        _log.warning(
          '[VAS][GLASSLESS] hybrid teardown before stopGlassless reset: $e',
          e,
          st,
        );
      }
    }
    // Mic restart stopGlassless must not clear hybrid manual-turn ownership.
    _resetTurnState(clearHybridProtocol: shouldTeardownHybrid);
    if (state.isActive) {
      state = state.copyWith(phase: VoiceActivityPhase.ready);
    }
  }

  void _startGlasslessMicLivenessWatchdog() {
    _glasslessMicLivenessTimer?.cancel();
    _glasslessMicLivenessTimer = Timer.periodic(
      _glasslessMicLivenessInterval,
      (_) => unawaited(checkGlasslessMicLiveness(reason: 'periodic')),
    );
    // Immediate check when returning from background (e.g. after a call).
    if (_glasslessResumeObserver == null) {
      _glasslessResumeObserver = _GlasslessResumeObserver(() {
        unawaited(checkGlasslessMicLiveness(reason: 'app_resumed'));
      });
      WidgetsBinding.instance.addObserver(_glasslessResumeObserver!);
    }
  }

  void _stopGlasslessMicLivenessWatchdog() {
    _glasslessMicLivenessTimer?.cancel();
    _glasslessMicLivenessTimer = null;
    final observer = _glasslessResumeObserver;
    if (observer != null) {
      WidgetsBinding.instance.removeObserver(observer);
      _glasslessResumeObserver = null;
    }
  }

  /// Marks the phone-mic stream dead (unrequested pause/stop) so the watchdog
  /// can restart it when safe (not during agent TTS / active call).
  void markGlasslessMicInterrupted({required String reason}) {
    final action = GlasslessMicFocusPolicy.decide(
      GlasslessMicFocusContext(
        glasslessStreaming: _glasslessStreaming,
        agentSpeaking: ref.read(agentSpeakingProvider),
        expectingAgentSpeech:
            ref.read(ttsAudioServiceProvider.notifier).isExpectingAgentSpeech ||
            ref
                .read(liveKitControllerProvider.notifier)
                .isCloudAgentReplyAudioPending,
        inferSuspendedForTts: _inferSuspendedForTts,
        coordinatorPhase: ref.read(conversationCoordinatorProvider),
        vasPhase: state.phase,
        realtimeInterruptionEnabled: ref
            .read(micMutingServiceProvider.notifier)
            .realtimeInterruptionEnabled,
        voiceSessionMode: ref.read(voiceSessionModeProvider),
        reason: reason,
      ),
    );
    if (action == GlasslessMicFocusAction.ignore) {
      return;
    }

    if (GlasslessMicFocusPolicy.shouldRecoverLiveKit(action)) {
      unawaited(() async {
        try {
          await ref
              .read(liveKitControllerProvider.notifier)
              .recoverAfterAudioFocusInterruption('glassless_mic_$reason');
        } catch (e) {
          _log.fine('[VAS][GLASSLESS] focus recover during mic pause: $e');
        }
      }());
    }

    switch (action) {
      case GlasslessMicFocusAction.ignore:
        return;
      case GlasslessMicFocusAction.recoverAndRestartMicForBarge:
        _glasslessMicRestartDeferred = false;
        _log.info(
          '[VAS][GLASSLESS] Phone mic paused during cloud TTS ($reason) — '
          'recovering route + restarting mic for barge',
        );
        _lastGlasslessChunkAt = DateTime.now().subtract(
          _glasslessMicStaleThreshold,
        );
        unawaited(_scheduleGlasslessMicRestartForBarge(reason: reason));
        return;
      case GlasslessMicFocusAction.recoverAndDeferMic:
        _glasslessMicRestartDeferred = true;
        _log.info(
          '[VAS][GLASSLESS] Phone mic paused during TTS ($reason) — '
          'deferring mic restart (keeping TTS; barge unavailable until done)',
        );
        // Refresh liveness — do not subtract stale threshold (restarts mid-TTS).
        _lastGlasslessChunkAt = DateTime.now();
        return;
      case GlasslessMicFocusAction.deferMicOnly:
        _glasslessMicRestartDeferred = true;
        _log.warning(
          '[VAS][GLASSLESS] Phone mic interrupted ($reason) — '
          'scheduling settle-then-restart (Android often stays paused)',
        );
        // Keep liveness fresh so watchdog does not race the scheduled restart.
        _lastGlasslessChunkAt = DateTime.now();
        unawaited(_scheduleIdleMicRestartAfterFocusLoss(reason: reason));
        return;
      case GlasslessMicFocusAction.recoverAndWatchdog:
      case GlasslessMicFocusAction.markStaleAndWatchdog:
        _log.warning(
          '[VAS][GLASSLESS] Phone mic marked dead ($reason) — '
          'liveness watchdog will restart it',
        );
        _lastGlasslessChunkAt = DateTime.now().subtract(
          _glasslessMicStaleThreshold,
        );
        unawaited(checkGlasslessMicLiveness(reason: reason));
        return;
    }
  }

  Future<void> _scheduleGlasslessMicRestartForBarge({
    required String reason,
  }) async {
    await _glasslessMicRestartGate.scheduleRestart(
      stillValid: () => ref.mounted && _glasslessStreaming && !_pipelineHalted,
      restart: () => ref
          .read(liveKitControllerProvider.notifier)
          .restartPhoneMicAfterInterruption(reason: 'barge_focus_$reason'),
      onError: (e) {
        _log.warning('[VAS][GLASSLESS] barge mic restart failed: $e');
        unawaited(checkGlasslessMicLiveness(reason: 'barge_focus_$reason'));
      },
    );
  }

  /// Idle duck after join — restart mic if AudioRecord never resumes.
  Future<void> _scheduleIdleMicRestartAfterFocusLoss({
    required String reason,
  }) async {
    await _glasslessMicRestartGate.scheduleRestart(
      // Longer settle than barge (join duck ~0.5–1s).
      settleDelay: const Duration(milliseconds: 800),
      // Cancel if auto-resumed or TTS started.
      stillValid: () =>
          ref.mounted &&
          _glasslessStreaming &&
          !_pipelineHalted &&
          _glasslessMicRestartDeferred &&
          !ref.read(agentSpeakingProvider) &&
          !_inferSuspendedForTts,
      restart: () async {
        _glasslessMicRestartDeferred = false;
        _log.info(
          '[VAS][GLASSLESS] Idle focus-loss settle done — restarting phone mic '
          '($reason)',
        );
        await ref
            .read(liveKitControllerProvider.notifier)
            .restartPhoneMicAfterInterruption(reason: 'idle_focus_$reason');
      },
      onError: (e) {
        _log.warning('[VAS][GLASSLESS] Idle focus-loss mic restart failed: $e');
        _glasslessMicRestartDeferred = false;
        unawaited(checkGlasslessMicLiveness(reason: 'idle_focus_$reason'));
      },
    );
  }

  void onGlasslessMicInterruptionEnded() {
    if (!_glasslessMicRestartDeferred) {
      return;
    }
    // Auto-resumed — cancel scheduled restart.
    _log.info(
      '[VAS][GLASSLESS] Audio focus restored — recorder resumed, '
      'cancelling deferred restart',
    );
    _glasslessMicRestartDeferred = false;
    _lastGlasslessChunkAt = DateTime.now();
  }

  /// After local TTS, Android often left AudioRecord paused — restart capture.
  // ignore: unused_element -- only called from a sibling VAS mixin via its abstract decl
  void _flushDeferredGlasslessMicRestart({required String reason}) {
    if (!_glasslessMicRestartDeferred) {
      return;
    }
    _glasslessMicRestartDeferred = false;
    _log.info(
      '[VAS][GLASSLESS] TTS done — restarting deferred phone mic ($reason)',
    );
    // Force full stop→start — do not wait for stale-threshold / phase gates
    // (those caused a 6–10s dead mic after every phone-mode reply).
    unawaited(() async {
      try {
        await ref
            .read(liveKitControllerProvider.notifier)
            .restartPhoneMicAfterInterruption(reason: 'vas_post_tts:$reason');
      } catch (e) {
        _log.warning('[VAS][GLASSLESS] Post-TTS mic restart failed: $e');
        unawaited(checkGlasslessMicLiveness(reason: reason));
      }
    }());
  }

  /// Restarts the phone mic when the glassless stream went stale after a
  /// phone-call / audio-focus interruption.
  Future<void> checkGlasslessMicLiveness({required String reason}) async {
    if (!_glasslessStreaming || _pipelineHalted) {
      return;
    }
    if (_glasslessMicRestartInFlight || _glasslessMicRestartDeferred) {
      return;
    }
    if (_rxAudio != null) {
      return; // Halo session owns audio
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    if (ref.read(appOverlayManagerProvider)) {
      return;
    }
    if (_isStandbyActiveBlockingListening()) {
      return;
    }
    if (isDeviceModeSwitchInProgress()) {
      return;
    }

    if (ref.read(agentSpeakingProvider) ||
        ref.read(ttsAudioServiceProvider.notifier).isExpectingAgentSpeech ||
        _inferSuspendedForTts) {
      return;
    }
    // Cloud/hybrid: mic restart during userSpeaking steals WebRTC focus (silent reply).
    try {
      if (ref
          .read(liveKitControllerProvider.notifier)
          .isCloudAgentReplyAudioPending) {
        return;
      }
    } catch (_) {}
    final coordPhase = ref.read(conversationCoordinatorProvider);
    if (coordPhase == ConversationPhase.awaitingAgent ||
        coordPhase == ConversationPhase.agentSpeaking) {
      return;
    }

    final phase = state.phase;
    if (phase != VoiceActivityPhase.listening &&
        phase != VoiceActivityPhase.conversing) {
      return;
    }

    final lastChunkAt = _lastGlasslessChunkAt;
    if (lastChunkAt == null) {
      return;
    }
    final silence = DateTime.now().difference(lastChunkAt);
    if (silence < _glasslessMicStaleThreshold) {
      return;
    }

    _log.warning(
      '[VAS][GLASSLESS] Mic stream stale for ${silence.inSeconds}s '
      '($reason) — restarting phone mic (call/focus interruption recovery)',
    );
    _glasslessMicRestartInFlight = true;
    try {
      await ref
          .read(liveKitControllerProvider.notifier)
          .restartPhoneMicAfterInterruption(reason: 'vas_mic_liveness:$reason');
    } catch (e) {
      _log.warning('[VAS][GLASSLESS] Mic liveness restart failed: $e');
    } finally {
      _glasslessMicRestartInFlight = false;
      // Grace window so the watchdog does not re-fire while capture warms up.
      _lastGlasslessChunkAt = DateTime.now();
    }
  }
}
