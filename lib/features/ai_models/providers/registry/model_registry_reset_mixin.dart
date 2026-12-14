part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// Restarting, stopping and recovering models, failed-model reloads and the
/// voice language switch.
mixin _ModelRegistryResetMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  // ── VAD + WW restart after AVAudioSession reconfiguration ─────────────────
  //
  // When LiveKit's TrackSubscribedEvent fires it reconfigures AVAudioSession,
  // which invalidates the CoreML contexts for silero_vad and wake_word.
  //
  // The SDK (transcription_controller.dart `_stopAudioModels`) stops models in
  // REVERSE order of start: Whisper components → wake_word → silero_vad.
  // Our restart mirrors this: stop WW → VAD, then start VAD → WW.
  //
  // After this call, QlipSdk.infer('silero_vad') works again.

  /// Restart VAD and WW models by fully invalidating then fresh-loading.
  ///
  /// CRITICAL: The E5RT CoreML corruption caused by AVAudioSession changes
  /// means `stopModel` + `startModel` on the SAME native slot is insufficient.
  /// We must fully invalidate (clear Dart-side `ready` flag) so `_loadModel`
  /// creates a fresh native slot via `QlipSdk.startModel`.
  ///
  /// Stop order: WW → VAD (SDK `_stopAudioModels` pattern — reverse of start).
  /// Start order: VAD → WW (SDK `_startAudioModels` pattern).
  Future<void> restartAudioModels({String reason = 'av_audio_session'}) async {
    final inFlight = _audioModelsRestartFuture;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _restartAudioModelsUnlocked(reason: reason);
    _audioModelsRestartFuture = future;
    try {
      await future;
    } finally {
      if (identical(_audioModelsRestartFuture, future)) {
        _audioModelsRestartFuture = null;
      }
    }
  }

  Future<void> _restartAudioModelsUnlocked({required String reason}) async {
    _log.info('[audio] Restarting VAD + WW ($reason)');

    // Phase 1: Stop in REVERSE order (SDK: WW → VAD)
    for (final id in [ModelId.wakeWord, ModelId.vad]) {
      final config = modelConfigs[id]!;
      try {
        await traceQlipCall(
          'stopModel',
          config.modelName,
          () => QlipSdk.stopModel(modelName: config.modelName),
        );
      } catch (_) {}
      _completers.remove(id);
      _updateStatus(id, const ModelStatus());
    }

    // Phase 2: Start in FORWARD order (SDK: VAD → WW)
    for (final id in [ModelId.vad, ModelId.wakeWord]) {
      try {
        await _loadModel(id);
      } catch (e) {
        _log.warning('[audio] Failed to restart $id: $e');
      }
    }

    _log.info('[audio] VAD + WW restarted ($reason)');
  }

  /// Stops [id] in QlipSdk and resets its registry status to idle.
  ///
  /// Call this when a consumer session ends (e.g. BT disconnect) so the next
  /// [ensureReady] call properly re-runs [QlipSdk.startModel] instead of
  /// returning immediately with a stale [ModelPhase.ready] status while
  /// QlipSdk has already freed the model internally.
  ///
  /// Safe to call on models in any phase — if idle, skips the native stop
  /// (calling `stopModel` on a never-started model corrupts the native
  /// QlipSdk registry and causes subsequent component operations to fail).
  ///
  /// Set [allowDuringSessionLoad] for intentional mid-sequence unload after
  /// first-run compile (OOM-safe). Prefetch/UI callers must leave it false.
  @override
  Future<void> stopAndResetModel(
    ModelId id, {
    bool allowDuringSessionLoad = false,
  }) async {
    final config = modelConfigs[id]!;
    final status = state[id]!;

    if (status.phase == ModelPhase.idle) {
      _log.info('[$id] Already idle — skipping invalidation');
      return;
    }

    if (!allowDuringSessionLoad &&
        ref.read(modelLoadSessionGateProvider).blocksPrefetchInvalidate(id)) {
      _log.info('[$id] Skipping invalidate — VAS connect load active');
      return;
    }

    if (id == ModelId.vlm &&
        !allowDuringSessionLoad &&
        ref.read(modelLoadSessionGateProvider).blocksVlmInvalidate()) {
      _log.info(
        '[vlm] Skipping warm-cache invalidate — capture session active',
      );
      return;
    }

    // background/inactive must keep models alive — no stopModel.
    if (_shouldSkipStopModelForBackground()) {
      _log.fine('[$id] Skipping invalidate — app backgrounded (SDK policy)');
      return;
    }

    _log.info(
      '[$id] Invalidating (${status.phase}) — stopping in QlipSdk and resetting to idle',
    );
    if (id == ModelId.vlm) {
      _vlmEnginesParked = false;
    }
    // Surface unload so connect UI does not freeze on a stale "Downloading 99%".
    _updateStatus(
      id,
      ModelStatus(
        phase: status.isReady || status.isLoading
            ? ModelPhase.loading
            : status.phase,
        progress: status.progress,
        activity: ModelActivity.unloading,
        errorMessage: status.errorMessage,
      ),
    );
    try {
      await traceQlipCall(
        'stopModel',
        config.modelName,
        () => QlipSdk.stopModel(modelName: config.modelName),
      );
    } catch (_) {}
    _completers.remove(id);
    _updateStatus(id, const ModelStatus());
  }

  /// Tear down all loaded models — call only on [AppLifecycleState.detached]
  Future<void> shutdownAllModels() async {
    _log.info('[registry] shutdownAllModels (detached lifecycle)');
    _ttsWarmedModels.clear();
    _vlmEnginesParked = false;
    for (final id in ModelId.values) {
      final config = modelConfigs[id]!;
      if (state[id]!.phase == ModelPhase.idle) {
        continue;
      }
      try {
        await traceQlipCall(
          'stopModel',
          config.modelName,
          () => QlipSdk.stopModel(modelName: config.modelName),
        );
      } catch (_) {}
      _completers.remove(id);
      _updateStatus(id, const ModelStatus());
    }
  }

  /// Returns the current [ModelStatus] for [id].
  ModelStatus statusOf(ModelId id) => state[id]!;

  /// Restores a native Qlip slot that Dart still thinks is Ready.
  ///
  /// No-op unless [error] is `Unknown model: …`. One in-flight restore per id.
  @override
  Future<bool> recoverUnknownNativeModelIfNeeded(
    Object error, {
    ModelId? fallbackId,
    bool force = false,
  }) async {
    if (!isUnknownNativeModelError(error)) {
      return false;
    }
    final id = modelIdFromUnknownNativeError(error, fallbackId: fallbackId);
    if (id == null) {
      _log.warning('[registry] Unknown model error with no mapped id: $error');
      return false;
    }
    if (!_mayRestoreNativeSlotForCurrentPipeline(id)) {
      return false;
    }
    if (!force) {
      final cooldownUntil = _unknownNativeRecoverCooldownUntil[id];
      if (cooldownUntil != null && DateTime.now().isBefore(cooldownUntil)) {
        return false;
      }
    }
    final status = state[id]!;
    if (status.isLoading) {
      return false;
    }
    // Idle means native has no slot on purpose — do not cold-start from infer.
    if (!force && !status.isReady && !status.hasError) {
      return false;
    }
    final inFlight = _unknownNativeRecoverInFlight[id];
    if (inFlight != null) {
      return inFlight;
    }
    final future = _restoreUnknownNativeSlot(id);
    _unknownNativeRecoverInFlight[id] = future;
    try {
      return await future;
    } finally {
      if (identical(_unknownNativeRecoverInFlight[id], future)) {
        _unknownNativeRecoverInFlight.remove(id);
      }
    }
  }

  /// Cloud-only: never start listening/speech models from an infer miss.
  /// Hybrid: never start Whisper/the voice model (cloud STT/TTS).
  bool _mayRestoreNativeSlotForCurrentPipeline(ModelId id) {
    switch (id) {
      case ModelId.whisper:
      case ModelId.tts:
        return VasCapability.isOnDeviceSpeechSupported();
      case ModelId.vad:
      case ModelId.wakeWord:
      case ModelId.smartTurn:
      case ModelId.speakerId:
        return VasCapability.isOnDeviceListeningSupported();
      case ModelId.nemotronDiarization:
        // Memory notes only run with full on-device speech.
        return VasCapability.isOnDeviceSpeechSupported();
      case ModelId.glinerel:
        // Memory tags: builds that carry it, with full on-device speech only.
        return GlinerelVoiceModel.inBuild &&
            VasCapability.isOnDeviceSpeechSupported();
      case ModelId.vlm:
      case ModelId.imageEmbedding:
      case ModelId.textEmbedding:
        return true;
    }
  }

  Future<bool> _restoreUnknownNativeSlot(ModelId id) async {
    // Heavy models: long cooldown — tight Unknown→startModel loops were
    // the main heat / "startModel stalled" source after +54/+55.
    final cooldown = switch (id) {
      ModelId.whisper ||
      ModelId.vlm ||
      ModelId.tts => const Duration(seconds: 45),
      _ => const Duration(seconds: 8),
    };
    _unknownNativeRecoverCooldownUntil[id] = DateTime.now().add(cooldown);
    final wasReady = state[id]!.isReady;
    _log.warning(
      '[registry] Native slot missing for $id — invalidate + startModel',
    );
    await stopAndResetModel(id, allowDuringSessionLoad: true);
    if (state[id]!.isReady && wasReady) {
      // invalidate skipped (background / gate) — do not pretend we restored.
      return false;
    }
    try {
      await ensureReady(id);
    } catch (e) {
      _log.warning(
        '[registry] Unknown-model recover ensureReady($id) failed: $e',
      );
      return false;
    }
    if (id == ModelId.whisper) {
      _whisperNeedsFullStart = false;
    }
    if (id == ModelId.vlm) {
      _vlmEnginesParked = false;
    }
    return state[id]!.isReady;
  }

  /// Marks [id] as failed after a runtime inference error — drives Settings banner.
  void markInferenceFailure(ModelId id, Object error) {
    if (isUnknownNativeModelError(error)) {
      unawaited(recoverUnknownNativeModelIfNeeded(error, fallbackId: id));
      return;
    }
    final msg = error.toString();
    _log.warning('[$id] Inference failure — surfacing in registry: $msg');
    if (id == ModelId.vlm) {
      _vlmEnginesParked = false;
    }
    _completers.remove(id);
    _updateStatus(id, ModelStatus(phase: ModelPhase.error, errorMessage: msg));
  }

  /// Invalidates every model in [ModelPhase.error], then reloads them.
  ///
  /// When nothing is in error, reloads tier-required models that are not ready.
  ///
  /// User Reload must stop native `startModel` even while connect/session load
  /// is active — otherwise the abandoned compile keeps running and a second
  /// start hangs until the process is killed.
  Future<void> reloadFailedModels({bool includeVision = true}) async {
    // A user Reload retries device-key setup now instead of waiting out the
    // backoff. Failures that need a restart (no retry time) stay blocked.
    if (_deviceKeyBlocked?.retryAt != null) {
      _deviceKeyBlocked = null;
    }
    final anyError = ModelId.values.any((id) => state[id]!.hasError);
    var targets = ModelId.values.where((id) => state[id]!.hasError).toList();
    if (!includeVision) {
      targets = [
        for (final id in targets)
          if (!ModelPrefetchCheckpoint.kVisionPrefetchModelIds.contains(id)) id,
      ];
    }
    if (targets.isEmpty && anyError) {
      _log.info(
        '[registry] reloadFailedModels — no eligible models '
        '(includeVision=$includeVision)',
      );
      return;
    }
    if (targets.isEmpty) {
      final requiredIds = vasRequiredSessionModelIds(
        speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
      );
      targets = requiredIds
          .where((id) => !state[id]!.isReady && !state[id]!.isLoading)
          .toList();
    }
    if (targets.isEmpty) {
      _log.info('[registry] reloadFailedModels — nothing to reload');
      return;
    }

    _log.info('[registry] Reloading models: $targets');
    for (final id in targets) {
      await stopAndResetModel(id, allowDuringSessionLoad: true);
    }
    if (Platform.isIOS) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    // Serial on every platform — parallel iOS CoreML compiles race ANE
    // (`functionName must be nil`); Android QNN races Hexagon / errno 13.
    for (final id in targets) {
      await ensureReady(id).catchError((_) {});
    }
    if (Platform.isAndroid &&
        usesAndroidResidentLayout &&
        targets.contains(ModelId.whisper) &&
        targets.contains(ModelId.tts)) {
      await ensureVoiceModelsResident();
    }
  }

  Future<void> setTtsLanguage(VoiceLanguage language) async {
    final config = modelConfigs[ModelId.tts]!;

    // If still loading, wait first.
    if (state[ModelId.tts]!.isLoading) {
      await _completers[ModelId.tts]?.future.catchError((_) {});
    }

    // Unload the existing TTS model if it was started.
    if (state[ModelId.tts]!.isReady) {
      _updateStatus(
        ModelId.tts,
        const ModelStatus(
          phase: ModelPhase.loading,
          activity: ModelActivity.unloading,
        ),
      );
      // The setting is already saved, so [config] names the new language's
      // model; stop the one that is actually running.
      final running = _runningTtsModelName ?? config.modelName;
      try {
        await traceQlipCall(
          'stopModel',
          running,
          () => QlipSdk.stopModel(modelName: running),
        );
      } catch (_) {}
      _runningTtsModelName = null;
      _updateStatus(ModelId.tts, const ModelStatus());
      _completers.remove(ModelId.tts);
    }

    _log.info(
      '[tts] Switching language → ${language.ttsToken} (whisper: ${language.whisperCode})',
    );
    final completer = Completer<void>();
    _completers[ModelId.tts] = completer;
    final ttsLangOnDisk = ModelPrefetchCheckpoint().isModelDiskCached(
      ModelId.tts,
    );
    _updateStatus(
      ModelId.tts,
      ModelStatus(
        phase: ModelPhase.loading,
        activity: ttsLangOnDisk
            ? ModelActivity.loading
            : ModelActivity.downloading,
      ),
    );
    _progressSub ??= QlipSdk.onProgress.listen(_onSdkProgress);

    try {
      // A new language's voice may be a new download.
      await ModelDownloadRoom.ensure(ModelId.tts);
      await _ensureSdkInitialized();
      // [config] is already the new language's model with its own voice and
      // settings (Phonon / Pocket TTS: one model per language).
      await _startModelGuarded(
        ModelId.tts,
        config,
        startConfigOverride: config.config!,
      );
      _runningTtsModelName = config.modelName;
      await _finalizeTtsLoad(config.modelName);

      _updateStatus(
        ModelId.tts,
        const ModelStatus(phase: ModelPhase.ready, progress: 1.0),
      );
      _log.info('[tts] Language switched to ${language.ttsToken}');
      completer.complete();
    } catch (e, st) {
      final msg = _userFacingLoadError(e);
      _logLoadFailure(ModelId.tts, e, st);
      _updateStatus(
        ModelId.tts,
        ModelStatus(phase: ModelPhase.error, errorMessage: msg),
      );
      completer.completeError(e, st);
    }
  }
}
