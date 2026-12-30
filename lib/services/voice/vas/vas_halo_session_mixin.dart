part of 'package:noa/services/voice_activity_service.dart';

/// Halo session start / stop (S5): BLE mic attach, model preload, and LC3 decoder wiring.
mixin VasHaloSessionMixin on _$VoiceActivityService, VasStateMixin {
  // ── Abstract cross-mixin dependencies (satisfied by sibling VAS mixins) ──
  Future<void> _attachBleAudioListener(BrilliantDevice device);
  Future<void> _attachLc3DecoderListener();
  Future<void> _tearDownMicPipeline({bool unloadModels = true});
  void _notifyStandbyListeningStopped();
  // ignore: unused_element_parameter -- mirrors the concrete signature in VasOperationsMixin
  void _resetTurnState({bool clearHybridProtocol = true});
  void _showListeningHint({int delay = 400});
  Future<void> _teardownBleAudioListener();
  Future<void> preloadModels();
  void _dropCloudNote();

  // ── Halo start / stop ─────────────────────────────────────────

  Future<void> start(BrilliantDevice device) async {
    if (state.isActive) {
      _log.info('[VAS] Already active (${state.phase}) — ignoring start()');
      return;
    }

    _sessionMode = ref.read(voiceSessionModeProvider);
    _log.info('[VAS] Starting service...');
    _resetTurnState();

    // A note belongs to the session that opened it. Nothing else clears the
    // flag — not a BLE reconnect, not a rejoin — so a capture left open by an
    // earlier session came back with the HUD stuck on "Capturing for memory"
    // and the wake word never scored (WW is gated off while a note is active).
    // A soft rejoin keeps VAS active and returns above, so a live note is safe.
    if (ref.read(isNoteTakingActiveProvider)) {
      _log.info('[VAS] Stale note-taking flag cleared — new Halo session');
      ref.read(isNoteTakingActiveProvider.notifier).state = false;
      _dropCloudNote();
    }

    // If models are not loaded yet, wait for preload to finish.
    if (state.phase == VoiceActivityPhase.inactive ||
        state.phase == VoiceActivityPhase.error) {
      await preloadModels();
    } else if (state.phase == VoiceActivityPhase.loading) {
      _log.info('[VAS] Models still loading, waiting...');
      while (state.phase == VoiceActivityPhase.loading) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }

    // If preload failed, abort start.
    if (state.phase == VoiceActivityPhase.error) {
      _log.warning('[VAS] Cannot start because models failed to load.');
      return;
    }

    _setDeviceStandbyActive(false);
    _standbyAudioPending.clear();

    await _teardownBleAudioListener();

    if (kMicUsesLc3) {
      await _attachLc3DecoderListener();
    }

    _rxAudio = RxAudio(streaming: true);
    await _attachBleAudioListener(device);

    _inWakeWordPhase = true;
    _postTransitionSilenceFrames = _postTransitionFastResetFrames;
    state = state.copyWith(phase: VoiceActivityPhase.listening);
    await ref.read(aecBridgeServiceProvider.notifier).setHaloMicSession(true);
    _deferStandbyOnListeningStarted();
    ref.read(displayControllerProvider.notifier).setHaloMicStreaming(true);
    _log.info(
      '[VAS] Listening for wake word '
      '(post-load fast-reset armed, $_postTransitionFastResetFrames silence frames)',
    );
    _showListeningHint(delay: 300);
  }

  /// Stop VAS audio pipelines. Set [unloadModels] false when switching to Phone
  /// mode so resident VAD / wake-word weights stay loaded for the phone mic.
  Future<void> stop({bool unloadModels = true}) async {
    _log.info(
      unloadModels
          ? '[VAS] Stopping'
          : '[VAS] Stopping (keeping on-device models resident)',
    );
    if (Platform.isIOS) {
      try {
        await ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
        await ref
            .read(ttsAudioServiceProvider.notifier)
            .teardownNativePlayback();
      } catch (e) {
        _log.fine('[VAS] TTS teardown during stop (non-fatal): $e');
      }
    }
    await _tearDownMicPipeline(unloadModels: unloadModels);
    _notifyStandbyListeningStopped();
    await ref.read(aecBridgeServiceProvider.notifier).setHaloMicSession(false);
    ref.read(displayControllerProvider.notifier).setHaloMicStreaming(false);
    if (unloadModels) {
      state = const VoiceActivityState();
    } else {
      _applyResidentModelPhaseAfterSoftStop();
    }
  }

  void _applyResidentModelPhaseAfterSoftStop() {
    final registry = ref.read(modelRegistryProvider);
    if (areVasSessionModelsReady(registry)) {
      state = state.copyWith(phase: VoiceActivityPhase.ready);
      return;
    }
    final vadReady = registry[ModelId.vad]?.isReady ?? false;
    final wwReady = registry[ModelId.wakeWord]?.isReady ?? false;
    if (vadReady && wwReady) {
      state = state.copyWith(phase: VoiceActivityPhase.ready);
      return;
    }
    state = const VoiceActivityState();
  }

  /// Routes phone-mic PCM through the same VAD pipeline as Halo BLE audio.
}
