part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// Loading one model, and the voice model's tuning and warm-up.
mixin _ModelRegistryLoadMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  // ── Internal loading ───────────────────────────────────────────────────────

  /// Core load routine for a single model.
  ///
  /// Runs [QlipSdk.startModel] on a background isolate via Dart's async
  /// scheduler — QlipSdk's Dart bindings offload heavy work to a native
  /// thread, so this does not block the UI isolate.
  @override
  Future<void> _loadModel(ModelId id) async {
    // Guard: don't re-enter if somehow called twice before state updates.
    if (_completers[id]?.isCompleted == false) {
      return _completers[id]!.future;
    }

    final completer = Completer<void>();
    _completers[id] = completer;

    final config = modelConfigs[id]!;
    _log.info('[$id] Loading (type=${config.modelType})');

    final onDisk = ModelPrefetchCheckpoint().isModelDiskCached(id);
    _updateStatus(
      id,
      ModelStatus(
        phase: ModelPhase.loading,
        activity: onDisk ? ModelActivity.loading : ModelActivity.downloading,
      ),
    );

    // Subscribe to SDK download progress for this model.
    // We filter by model_name so concurrent loads update the right entry.
    _progressSub ??= QlipSdk.onProgress.listen(_onSdkProgress);

    try {
      // Not on the phone yet: only download when there is room for it.
      if (!onDisk) {
        await ModelDownloadRoom.ensure(id);
      }
      // Initialise the SDK once globally — MUST be exactly once because
      // QlipSdkPlugin.handleInitialize() creates a NEW ModelManager,
      // wiping all previously registered models.
      await _ensureSdkInitialized();

      // Bytes on disk → Loading until SDK phases arrive. Do not invent
      // Compiling on iOS — that comes from ModelLoadPhase. Android still
      // flips Downloading→Loading at 99% (no compile phase).
      final current = state[id]!;
      if (current.isLoading && onDisk) {
        _updateStatus(
          id,
          current.copyWith(
            activity: ModelActivity.loading,
            progress: current.progress > 0 ? current.progress : 0.0,
          ),
        );
      } else if (current.isLoading &&
          !Platform.isIOS &&
          current.activity == ModelActivity.downloading &&
          current.progress >= 0.99) {
        _updateStatus(id, current.copyWith(activity: ModelActivity.loading));
      }

      final loadSw = Stopwatch()..start();
      final preStartActivity = state[id]!.activity;
      _log.info(
        '[$id] startModel begin activity=$preStartActivity '
        'progress=${state[id]!.progress.toStringAsFixed(3)} '
        'revision=${config.revision ?? 'main'}',
      );
      await _startModelGuarded(id, config);
      final startModelMs = loadSw.elapsedMilliseconds;
      _log.info('[$id] startModel done in ${startModelMs}ms');
      _startGenerations[id] = startGeneration(id) + 1;

      if (id == ModelId.tts) {
        _runningTtsModelName = config.modelName;
        final warmSw = Stopwatch()..start();
        await _finalizeTtsLoad(config.modelName);
        _log.info(
          '[tts] finalize/warm-up done in ${warmSw.elapsedMilliseconds}ms',
        );
      }
      if (id == ModelId.whisper) {
        _isWhisperEncoderLoaded = true;
        _whisperNeedsFullStart = false;
      }
      if (id == ModelId.vlm) {
        await _applyAndroidVlmRuntimeTuning(config.modelName);
      }
      if (id == ModelId.glinerel) {
        final warmupMs = await _warmupGlinerel(config.modelName);
        if (developerModeAllowed) {
          ref
              .read(glinerelLatencyTrackerProvider.notifier)
              .recordLoad(
                device: await _deviceLabel(),
                startModelMs: startModelMs,
                warmupMs: warmupMs,
              );
        }
      }

      _updateStatus(
        id,
        const ModelStatus(phase: ModelPhase.ready, progress: 1.0),
      );
      _log.info(
        '[$id] Ready (total load ${loadSw.elapsedMilliseconds}ms, '
        'startModel ${startModelMs}ms)',
      );
      completer.complete();
    } catch (e, st) {
      final msg = _userFacingLoadError(e);
      _logLoadFailure(id, e, st);
      await _stopNativeModelBestEffort(config.modelName);
      _updateStatus(
        id,
        ModelStatus(phase: ModelPhase.error, errorMessage: msg),
      );
      if (!completer.isCompleted) {
        // Swallow the completer error if nobody piggy-backed — otherwise
        // completeError is an unhandled zone error (Crashlytics Fatal) even
        // when [ensureReady] already catches the rethrow.
        completer.future.ignore();
        completer.completeError(e, st);
      }
      rethrow;
    }
  }

  /// Primes inference caches and applies Android runtime tuning after load.
  @override
  Future<void> _finalizeTtsLoad(String modelName) async {
    // Stage iOS+Android examples: Hello-world inferStream once per process.
    if (!_ttsWarmedModels.contains(modelName)) {
      final prior = state[ModelId.tts]!;
      if (prior.isLoading) {
        _updateStatus(
          ModelId.tts,
          prior.copyWith(activity: ModelActivity.warmingUp),
        );
      }
      await _warmupTts(modelName);
      _ttsWarmedModels.add(modelName);
    } else {
      _log.info('[tts] Skip warm-up inference — already primed this process');
    }
    // Android perf pins still apply on every startModel.
    await _applyAndroidTtsRuntimeTuning(modelName);
  }

  /// Pin TTS worker threads and apply perf profile after load (Android).
  Future<void> _applyAndroidTtsRuntimeTuning(String modelName) async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      final ok = await QlipSdk.setLlmPerfProfile(
        modelName: modelName,
        profile: VasPlatformModelSettings.ttsAndroidPerfProfile,
      );
      if (!ok) {
        _log.fine(
          '[tts] setLlmPerfProfile(${VasPlatformModelSettings.ttsAndroidPerfProfile}) not applied',
        );
      }
    } catch (e) {
      _log.fine('[tts] setLlmPerfProfile skipped: $e');
    }
  }

  /// The GLiNEREL warm-up line: one short extraction, as in TheStage's
  /// GLiNEREL example, because the relation engine loads on its first use.
  /// The first run on a much longer line than before is still slow (4.7–5+ s
  /// on an iPhone 13, then 40–300 ms); the 15 s background limit lets such a
  /// run finish once.
  static const String _glinerelWarmupLine =
      'My sister Sara works at Google in London and lives in Camden.';

  /// Runs one GLiNEREL call on [_glinerelWarmupLine]. A failure only logs:
  /// the model is loaded, the first real line pays the warm-up instead.
  /// Returns how long it took, or null when it failed.
  Future<int?> _warmupGlinerel(String modelName) async {
    final prior = state[ModelId.glinerel]!;
    if (prior.isLoading) {
      _updateStatus(
        ModelId.glinerel,
        prior.copyWith(activity: ModelActivity.warmingUp),
      );
    }
    final sw = Stopwatch()..start();
    try {
      await QlipSdk.infer(
        modelName: modelName,
        inputJson: GlinerelV1.inferInput(
          _glinerelWarmupLine,
          GlinerelV1.relationCalls.first,
        ),
      );
      _log.info('[glinerel] Warm-up done in ${sw.elapsedMilliseconds}ms');
      return sw.elapsedMilliseconds;
    } catch (e) {
      _log.warning('[glinerel] Warm-up failed (non-fatal): $e');
      return null;
    }
  }

  /// e.g. `iPhone 13 · iOS 27.3` or `Google Pixel 10 · Android 17`, for
  /// comparing load numbers across devices.
  static Future<String> _deviceLabel() async {
    try {
      if (Platform.isIOS) {
        final ios = await DeviceInfoPlugin().iosInfo;
        return '${ios.modelName} · iOS ${ios.systemVersion}';
      }
      if (Platform.isAndroid) {
        final android = await DeviceInfoPlugin().androidInfo;
        return '${android.manufacturer} ${android.model} · '
            'Android ${android.version.release}';
      }
    } catch (e) {
      _log.fine('[glinerel] Device name read failed: $e');
    }
    return Platform.operatingSystem;
  }

  /// Pin VLM inference worker to prime cores (Android).
  Future<void> _applyAndroidVlmRuntimeTuning(String modelName) async {
    if (!Platform.isAndroid) {
      return;
    }
    try {
      await QlipSdk.applyCpuBoost(modelName: modelName, enable: true);
      _log.fine('[vlm] applyCpuBoost enabled');
    } catch (e) {
      _log.fine('[vlm] applyCpuBoost skipped: $e');
    }
  }

  /// Primes the CoreML ANE / NPU execution plans and caches for the voice model.
  /// Generates a silent inference loop. This prevents a massive latency
  /// spike on the first spoken sentence after loading the model.
  Future<void> _warmupTts(String modelName) async {
    _log.info('[tts] Running warm-up inference...');
    try {
      await for (final _ in QlipSdk.inferStream(
        modelName: modelName,
        inputJson: VasPlatformModelSettings.ttsInferInputJson(
          text: 'Hello world!',
        ),
        streamId: 'warmup',
      )) {}
      _log.info('[tts] Warm-up complete.');
    } catch (e) {
      _log.warning('[tts] Warm-up failed (non-fatal): $e');
    }
  }
}
