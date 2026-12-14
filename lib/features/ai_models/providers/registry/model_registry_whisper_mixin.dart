part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// Whisper encoder load, unload and restore around VLM use.
mixin _ModelRegistryWhisperMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  // iOS: the Whisper encoder stays resident for the session.
  // Android: every model stays resident (Whisper, voice, vision, notes).

  /// Free Whisper memory/NPU before VLM caption (vision on).
  ///
  /// iOS: unload encoder components (model stays started).
  /// Android: no-op — Whisper stays on Hexagon next to the VLM.
  Future<void> unloadWhisperComponents() async {
    if (usesAndroidResidentLayout) {
      return;
    }
    if (!VisionPipelineConfig.captionEnabled) {
      _log.fine(
        '[whisper] unloadWhisperComponents ignored (vision off — encoder resident)',
      );
      return;
    }
    // Never tear down Whisper while it is (or is about to be) transcribing.
    // Caption windows are idle / postResponse only — awaitingAgent is not
    // (TTS can start any moment; Whisper↔VLM thrash glitches Halo LC3).
    final phase = ref.read(conversationCoordinatorProvider);
    final sttActive = ref.read(sttAudioServiceProvider);
    if (sttActive || phase == ConversationPhase.userSpeaking) {
      _log.info(
        '[whisper] unloadWhisperComponents skipped — STT active '
        '(phase=$phase stt=$sttActive)',
      );
      return;
    }
    // Ambient memory capture rotates its STT, so sttActive dips between clips.
    // Unloading in that gap kills transcription for the rest of the session.
    if (ref.read(isNoteTakingActiveProvider)) {
      _log.info(
        '[whisper] unloadWhisperComponents skipped — note-taking session active',
      );
      return;
    }
    // Never steal ANE from the voice model while Halo is playing — that glitches LC3 TX.
    // Also hold Whisper while agent reply is imminent (awaitingAgent) so a
    // deferred caption cannot unload the encoder right before TTS starts.
    final ttsActive =
        ref.read(ttsAudioServiceProvider) ||
        ref.read(agentSpeakingProvider) ||
        phase == ConversationPhase.agentSpeaking ||
        phase == ConversationPhase.awaitingAgent ||
        HaloAudioTxBridge.isSpeechTransmitting;
    if (ttsActive) {
      _log.info(
        '[whisper] unloadWhisperComponents skipped — TTS/reply window '
        '(phase=$phase)',
      );
      return;
    }
    if (!_isWhisperEncoderLoaded) {
      return;
    }
    try {
      _log.info('[whisper] Unloading encoder for VLM (vision active)');
      // Component park only — keep registry Ready; full invalidate owns idle.
      await traceQlipCall(
        'unloadModelComponents',
        modelConfigs[ModelId.whisper]!.modelName,
        () => QlipSdk.unloadModelComponents(
          modelName: modelConfigs[ModelId.whisper]!.modelName,
          componentIds: _whisperComponents,
        ),
      );
      _isWhisperEncoderLoaded = false;
    } catch (e) {
      _log.warning('[whisper] unloadModelComponents failed: $e');
    }
  }

  void _markWhisperStoppedForVlm() {
    _isWhisperEncoderLoaded = false;
    _whisperNeedsFullStart = true;
    _completers.remove(ModelId.whisper);
    // Native slot is gone — keep Flutter phase in sync (Settings + STT).
    // Unload already completed in the caller; do not flash a fake unloading stage.
    _updateStatus(ModelId.whisper, const ModelStatus());
  }

  /// Reload Whisper encoder components (await completion).
  ///
  /// No-op if Whisper is not yet loaded (model slot must be registered first
  /// via [ensureReady]). Returns `false` when components could not be loaded.
  @override
  Future<bool> loadWhisperComponents() async {
    if (!state[ModelId.whisper]!.isReady) {
      _log.warning('[whisper] loadWhisperComponents skipped — model not ready');
      return false;
    }
    if (_isWhisperEncoderLoaded) {
      return true;
    }
    if (_whisperLoadFuture != null) {
      await _whisperLoadFuture;
      return _isWhisperEncoderLoaded;
    }
    // Publish the load so callers arriving while it runs wait on it instead
    // of starting their own (a wake can fire many at once). Errors reach the
    // caller through [load]; waiters just read [_isWhisperEncoderLoaded].
    final load = _doLoadWhisperComponents();
    _whisperLoadFuture = load
        .then<void>((_) {}, onError: (Object _) {})
        .whenComplete(() {
          _whisperLoadFuture = null;
        });
    return load;
  }

  /// Reload encoder in the background so VAD can resume without waiting.
  void loadWhisperComponentsInBackground() {
    if (_isWhisperEncoderLoaded || _whisperLoadFuture != null) {
      return;
    }
    if (!state[ModelId.whisper]!.isReady) {
      // Restore is fire-and-forget with no retry — if the slot is gone here,
      // STT and wake word stay dead until something else calls ensureReady.
      _log.warning(
        '[whisper] Background restore skipped — model slot not ready; '
        'STT/wake word remain unavailable',
      );
      return;
    }
    _whisperLoadFuture = _doLoadWhisperComponents().whenComplete(() {
      _whisperLoadFuture = null;
    });
  }

  Future<bool> _doLoadWhisperComponents() async {
    if (!state[ModelId.whisper]!.isReady) {
      return false;
    }
    if (_isWhisperEncoderLoaded) {
      return true;
    }
    _log.info(
      usesAndroidResidentLayout
          ? '[whisper] prepareModel(whisper) — Android NPU swap'
          : '[whisper] Loading encoder components',
    );
    final loadStart = DateTime.now();
    try {
      if (usesAndroidResidentLayout) {
        await QlipLifecycleAdapter.prepareWhisperForInference();
      } else {
        await QlipLifecycleAdapter.loadComponents(
          modelName: modelConfigs[ModelId.whisper]!.modelName,
          componentIds: _whisperComponents,
        );
      }
      _isWhisperEncoderLoaded = true;
      _log.info(
        '[whisper] Encoder components ready in '
        '${DateTime.now().difference(loadStart).inMilliseconds}ms',
      );
      return true;
    } catch (e) {
      _log.warning('[whisper] loadModelComponents failed: $e');
      if (usesAndroidResidentLayout && _isUnknownWhisperModelError(e)) {
        _log.info(
          '[whisper] prepareModel failed after VLM stop — full startModel',
        );
        _markWhisperStoppedForVlm();
        return _restoreWhisperAfterFullStop();
      }
      return false;
    }
  }

  /// Ensures Whisper is registered and encoder components are loaded before STT.
  Future<bool> ensureWhisperReadyForInference() async {
    if (_whisperNeedsFullStart || !state[ModelId.whisper]!.isReady) {
      try {
        final ok = await _restoreWhisperAfterFullStop();
        if (!ok) {
          return false;
        }
      } catch (e) {
        _log.warning('[whisper] ensureReady before STT failed: $e');
        return false;
      }
    }
    if (!state[ModelId.whisper]!.isReady) {
      return false;
    }
    if (_whisperLoadFuture != null) {
      await _whisperLoadFuture;
      return _isWhisperEncoderLoaded;
    }
    return loadWhisperComponents();
  }

  /// Full [startModel] after Android VLM [stopModel] (prepareModel is not enough).
  @override
  Future<bool> _restoreWhisperAfterFullStop() async {
    final inFlight = _whisperFullRestoreFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _doRestoreWhisperAfterFullStop();
    _whisperFullRestoreFuture = future;
    try {
      return await future;
    } finally {
      if (identical(_whisperFullRestoreFuture, future)) {
        _whisperFullRestoreFuture = null;
      }
    }
  }

  Future<bool> _doRestoreWhisperAfterFullStop() async {
    try {
      _log.info('[whisper] Full startModel restore (post-VLM / Unknown model)');
      await ensureReady(ModelId.whisper);
      _whisperNeedsFullStart = false;
      if (usesAndroidResidentLayout) {
        await ensureVoiceModelsResident();
      } else if (!_isWhisperEncoderLoaded) {
        await loadWhisperComponents();
      }
      return state[ModelId.whisper]!.isReady &&
          (!usesAndroidResidentLayout || _isWhisperEncoderLoaded);
    } catch (e) {
      _log.warning('[whisper] Full restore failed: $e');
      return false;
    }
  }
}
