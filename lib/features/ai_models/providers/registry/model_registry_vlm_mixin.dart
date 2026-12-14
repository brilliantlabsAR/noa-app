part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// VLM engine parking and keeping the voice models resident.
mixin _ModelRegistryVlmMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  // ── VLM engine parking (keep tokenizer resident) ───────────────────────────
  // Mirrors Stage vlm_voice_assistant: startModel once, then swap only the
  // heavy engine components (vision_encoder + decoder) in and out. The
  // tokenizer / model slot stays registered, so re-arming is fast and warm.

  /// Ensures VLM is registered and ready before on-device caption inference.
  ///
  /// Parked engines (tokenizer resident) reload via components — much faster
  /// than a cold [QlipSdk.startModel]. Android never parks them.
  Future<bool> ensureVlmReadyForInference() async {
    if (!state[ModelId.vlm]!.isReady) {
      _vlmEnginesParked = false;
      try {
        await ensureReady(ModelId.vlm);
      } catch (e) {
        _log.warning('[vlm] ensureReady before inference failed: $e');
        return false;
      }
      return state[ModelId.vlm]!.isReady;
    }

    if (!_vlmEnginesParked) {
      return true;
    }

    try {
      _log.info('[vlm] Reloading parked engine components (tokenizer warm)');
      await traceQlipCall(
        'loadModelComponents',
        modelConfigs[ModelId.vlm]!.modelName,
        () => QlipSdk.loadModelComponents(
          modelName: modelConfigs[ModelId.vlm]!.modelName,
          componentIds: _vlmEngineComponents,
        ),
      );
      _vlmEnginesParked = false;
      return true;
    } catch (e) {
      _log.warning('[vlm] Parked engine reload failed — full restart: $e');
      try {
        await stopAndResetModel(ModelId.vlm, allowDuringSessionLoad: true);
        await ensureReady(ModelId.vlm);
        return state[ModelId.vlm]!.isReady;
      } catch (e2) {
        _log.warning('[vlm] Full restart after park failure failed: $e2');
        return false;
      }
    }
  }

  /// Parks the VLM engines (vision_encoder + decoder) but keeps the model
  /// slot + tokenizer registered so the next caption re-arms quickly.
  ///
  /// iOS: native component unload. Android: no-op — the engines stay on
  /// Hexagon with every other model.
  Future<void> parkVlmEngines() async {
    if (usesAndroidResidentLayout) {
      return;
    }
    if (!state[ModelId.vlm]!.isReady || _vlmEnginesParked) {
      return;
    }
    try {
      await _parkVlmEnginesOnce();
    } catch (e) {
      if (isUnknownNativeModelError(e)) {
        final missing = modelIdFromUnknownNativeError(e);
        _log.warning('[vlm] Park hit unknown native slot ($missing): $e');
        final recovered = await recoverUnknownNativeModelIfNeeded(e);
        if (recovered) {
          try {
            await _parkVlmEnginesOnce();
            return;
          } catch (e2) {
            _log.warning(
              '[vlm] Park retry after unknown-model recover failed: $e2',
            );
          }
        }
        // Missing whisper/etc must not unload a healthy VLM slot.
        if (missing != null && missing != ModelId.vlm) {
          return;
        }
      }
      _log.warning('[vlm] Park failed — falling back to full invalidate: $e');
      await stopAndResetModel(ModelId.vlm, allowDuringSessionLoad: true);
    }
  }

  Future<void> _parkVlmEnginesOnce() async {
    await traceQlipCall(
      'unloadModelComponents',
      modelConfigs[ModelId.vlm]!.modelName,
      () => QlipSdk.unloadModelComponents(
        modelName: modelConfigs[ModelId.vlm]!.modelName,
        componentIds: _vlmEngineComponents,
      ),
    );
    _vlmEnginesParked = true;
    _log.info('[vlm] Engines parked (tokenizer resident)');
  }

  /// Parks VLM engines when no captions are queued or in flight.
  Future<void> parkVlmIfIdle({required bool captionQueueEmpty}) async {
    if (!captionQueueEmpty) {
      return;
    }
    final gate = ref.read(modelLoadSessionGateProvider);
    if (gate.isVlmCaptionActive) {
      _log.fine('[vlm] Skipping release — caption in flight');
      return;
    }
    await parkVlmEngines();
  }

  /// After connect load or VLM: Whisper back on the NPU.
  @override
  Future<void> ensureVoiceModelsResident() async {
    if (!usesAndroidResidentLayout) {
      if (!_isWhisperEncoderLoaded) {
        await loadWhisperComponents();
      }
      return;
    }
    if (!state[ModelId.whisper]!.isReady || !state[ModelId.tts]!.isReady) {
      return;
    }
    _log.info('[registry] ensureVoiceModelsResident (Android)');
    await _withHexagonPrepareLock(() async {
      try {
        await QlipLifecycleAdapter.prepareWhisperForInference();
        _isWhisperEncoderLoaded = true;
      } catch (e) {
        final recovered = await recoverUnknownNativeModelIfNeeded(
          e,
          fallbackId: ModelId.whisper,
        );
        if (recovered) {
          try {
            await QlipLifecycleAdapter.prepareWhisperForInference();
            _isWhisperEncoderLoaded = true;
            return;
          } catch (e2) {
            _log.warning(
              '[registry] ensureVoiceModelsResident retry failed: $e2',
            );
            return;
          }
        }
        _log.warning('[registry] ensureVoiceModelsResident failed: $e');
      }
    });
  }

  /// Fire-and-forget Whisper check after TTS: Whisper stays resident on
  /// Android, so this only acts when it was stopped (restore) or never put
  /// on Hexagon this session.
  void prepareWhisperForListeningInBackground() {
    if (!usesAndroidResidentLayout) {
      return;
    }
    if (_whisperNeedsFullStart || !state[ModelId.whisper]!.isReady) {
      unawaited(_restoreWhisperAfterFullStop());
      return;
    }
    if (_isWhisperEncoderLoaded) {
      return;
    }
    unawaited(
      _withHexagonPrepareLock(() async {
        await QlipLifecycleAdapter.prepareWhisperForInference();
        _isWhisperEncoderLoaded = true;
      }),
    );
  }
}
