part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// SDK download / load progress events and model status updates.
mixin _ModelRegistryProgressMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  @override
  void _onSdkProgress(Map<String, dynamic> event) {
    final modelName = event['model_name'] as String?;
    if (modelName == null) {
      return;
    }

    // Apple SDK asset provenance: apple / hf fallback / cache.
    final assetSource = event['source'] as String?;
    final assetKey = '$assetSource|${event['phase']}';
    if (assetSource != null && _lastLoggedAsset[modelName] != assetKey) {
      _lastLoggedAsset[modelName] = assetKey;
      _log.info(
        '[asset] $modelName source=$assetSource phase=${event['phase']} '
        'content=${event['content_id']} reason=${event['reason']}',
      );
    }

    if (Platform.isAndroid) {
      final loadFromPhase = event['phase'] != null
          ? ModelLoadStatus.fromMap(event)
          : null;
      final statusRaw = event['status'] as String?;
      final waitingPhase =
          loadFromPhase != null && loadFromPhase.phase.isWaiting
          ? loadFromPhase.phase
          : ModelLoadPhase.parse(statusRaw);
      if (waitingPhase.isWaiting) {
        _handleAiPackWaiting(
          modelName: modelName,
          phase: waitingPhase,
          event: event,
        );
        return;
      }
    }

    _aiPackConfirmDialogShown = false;

    // Find the ModelId whose config.modelName matches.
    final entry = modelConfigs.entries
        .where((e) => e.value.modelName == modelName)
        .firstOrNull;

    if (entry == null) {
      return; // Unmatched — ignore silently to avoid log spam.
    }

    final id = entry.key;
    _aiPackParked.remove(id);
    if (!state[id]!.isLoading) {
      return;
    }

    if (assetSource != null && event['phase'] == 'prepared') {
      _enginesPrepared.add(id);
      // NeuTTS sent no status after this until it was started, so the UI
      // stayed on "Downloading…" for minutes (10-04). Files are on disk now.
      final prior = state[id]!;
      if (prior.activity == ModelActivity.downloading ||
          prior.activity == ModelActivity.unpacking) {
        _updateStatus(
          id,
          prior.copyWith(activity: ModelActivity.loading, clearBytes: true),
        );
      }
    }

    if (event['phase'] != null) {
      _applySdkLoadStatus(id, event);
      return;
    }

    final progressRaw = event['progress'];
    if (progressRaw is! num) {
      return;
    }
    final load = ModelLoadStatus.fromMap(event);
    _applySdkProgressHeuristic(
      id,
      progressRaw.toDouble(),
      downloadedBytes: load.downloadedBytes,
      totalBytes: load.totalBytes,
    );
  }

  void _handleAiPackWaiting({
    required String modelName,
    required ModelLoadPhase phase,
    required Map<String, dynamic> event,
  }) {
    _log.info('[$modelName] AI pack wait: ${phase.wireName}');
    if (phase == ModelLoadPhase.waitingForConfirmation &&
        !_aiPackConfirmDialogShown) {
      _aiPackConfirmDialogShown = true;
      unawaited(AiPackConfirmationBridge.showConfirmation());
    }
    final waitId = modelConfigs.entries
        .where((e) => e.value.modelName == modelName)
        .firstOrNull
        ?.key;
    if (waitId == null) {
      return;
    }
    _aiPackParked.add(waitId);
    _lastProgressBeat[waitId] = DateTime.now();
    if (!state[waitId]!.isLoading) {
      return;
    }
    final withPhase = <String, dynamic>{...event, 'phase': phase.wireName};
    _applySdkLoadStatus(waitId, withPhase);
  }

  /// iOS `on_status` phases. [ModelLoadPhase.ready] is ignored — Noa owns
  /// ready after TTS warm-up. Missing/unknown phase falls back to the
  /// progress heuristic when a fraction is present.
  void _applySdkLoadStatus(ModelId id, Map<String, dynamic> event) {
    final load = ModelLoadStatus.fromMap(event);
    final prior = state[id]!;
    if (prior.activity == ModelActivity.warmingUp ||
        prior.activity == ModelActivity.unloading) {
      return;
    }

    final mapped = ModelProgressActivity.fromSdkLoadStatus(
      prior: prior.activity,
      phase: load.phase,
      isAndroid: Platform.isAndroid,
    );
    if (mapped == null) {
      // Apple asset events (`acquiring`, `prepared`, `fallback`) have no
      // activity mapping but prove the native start is alive — keep the
      // stall watchdog from firing during a silent Apple acquisition.
      _lastProgressBeat[id] = DateTime.now();
      final progressRaw = event['progress'];
      if (progressRaw is num && load.phase != ModelLoadPhase.ready) {
        _applySdkProgressHeuristic(
          id,
          progressRaw.toDouble(),
          downloadedBytes: load.downloadedBytes,
          totalBytes: load.totalBytes,
        );
      }
      return;
    }

    final downloading = mapped == ModelActivity.downloading;
    final waiting =
        mapped == ModelActivity.waitingForWifi ||
        mapped == ModelActivity.waitingForConfirmation ||
        mapped == ModelActivity.waitingForNetwork ||
        mapped == ModelActivity.retrying;
    if (mapped == ModelActivity.waitingForNetwork) {
      _baNetworkParked.add(id);
    } else {
      _baNetworkParked.remove(id);
    }
    final hasBytes = SdkProgressTick.hasBytes(
      load.downloadedBytes,
      load.totalBytes,
    );
    var progress = prior.progress;
    if (downloading && load.progress != null) {
      progress = load.progress!;
      final lastPct = _lastKnownPct[id] ?? -1;
      final publish = SdkProgressTick.shouldPublish(
        progress: progress,
        lastKnownPct: lastPct,
        downloadedBytes: load.downloadedBytes,
        priorDownloadedBytes: prior.downloadedBytes,
      );
      if (!publish && prior.activity == mapped) {
        _lastProgressBeat[id] = DateTime.now();
        return;
      }
      _lastKnownPct[id] = (progress * 100).toInt();
    }

    final hasEngines = (load.engineCount ?? 0) > 0 && load.engineIndex != null;
    final engineIndex = hasEngines ? load.engineIndex : null;
    final engineCount = hasEngines ? load.engineCount : null;
    if (!downloading &&
        !waiting &&
        prior.activity == mapped &&
        prior.engineIndex == engineIndex &&
        prior.engineCount == engineCount) {
      _lastProgressBeat[id] = DateTime.now();
      return;
    }

    _updateStatus(
      id,
      prior.copyWith(
        progress: progress,
        activity: mapped,
        engineIndex: engineIndex,
        engineCount: engineCount,
        downloadedBytes: hasBytes ? load.downloadedBytes : null,
        totalBytes: hasBytes ? load.totalBytes : null,
        clearEngineCounters: !hasEngines,
        clearBytes: !hasBytes && !downloading && !waiting,
      ),
    );
    _lastProgressBeat[id] = DateTime.now();
    final bytesLog = hasBytes
        ? ', bytes=${load.downloadedBytes}/${load.totalBytes}'
        : '';
    final statusKey =
        '${load.phase.name}|$mapped|$engineIndex/$engineCount|'
        '${downloading ? (progress * 20).floor() : ''}';
    if (_lastLoggedStatus[id] == statusKey) {
      return;
    }
    _lastLoggedStatus[id] = statusKey;
    _log.info(
      '[$id] Load status: ${load.phase.name} '
      '(activity=$mapped'
      '${hasEngines ? ", engine=$engineIndex/$engineCount" : ""}'
      '${downloading ? ", ${(progress * 100).toStringAsFixed(1)}%" : ""}'
      '$bytesLog)',
    );
  }

  void _applySdkProgressHeuristic(
    ModelId id,
    double progress, {
    int? downloadedBytes,
    int? totalBytes,
  }) {
    _baNetworkParked.remove(id);
    final pct = (progress * 100).toInt();
    final lastPct = _lastKnownPct[id] ?? -1;
    final prior = state[id]!;
    final hasBytes = SdkProgressTick.hasBytes(downloadedBytes, totalBytes);
    if (!SdkProgressTick.shouldPublish(
      progress: progress,
      lastKnownPct: lastPct,
      downloadedBytes: downloadedBytes,
      priorDownloadedBytes: prior.downloadedBytes,
    )) {
      _lastProgressBeat[id] = DateTime.now();
      return;
    }
    _lastKnownPct[id] = pct;
    // Near-complete download → native start. iOS CoreML/ANE is "Compiling";
    // Android QNN zips have no compile ticks — "Loading". Do not freeze
    // Android on Loading when HF % ticks resume (Whisper/VLM/TTS).
    final activity = ModelProgressActivity.fromSdkProgress(
      prior: prior.activity,
      progress: progress,
      isIos: Platform.isIOS,
    );
    _updateStatus(
      id,
      prior.copyWith(
        progress: progress,
        activity: activity,
        downloadedBytes: hasBytes ? downloadedBytes : null,
        totalBytes: hasBytes ? totalBytes : null,
      ),
    );
    _lastProgressBeat[id] = DateTime.now();

    // Log only at 10% milestones and on completion.
    final milestone = pct ~/ 10 * 10;
    final lastMilestone = (lastPct ~/ 10) * 10;
    if (progress == 1.0 || milestone != lastMilestone) {
      final bytesLog = hasBytes ? ', bytes=$downloadedBytes/$totalBytes' : '';
      _log.info(
        '[$id] Download progress: ${(progress * 100).toStringAsFixed(1)}% '
        '(activity=$activity$bytesLog)',
      );
    }
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  @override
  void _updateStatus(ModelId id, ModelStatus status) {
    // Whisper stopped (e.g. the first-run post-compile unload): the next STT
    // must load its encoder again.
    if (id == ModelId.whisper && !status.isReady) {
      _isWhisperEncoderLoaded = false;
    }
    state = {...state, id: status};
  }

  @override
  String _userFacingLoadError(Object e) {
    if (e is ModelUnavailableException) {
      return e.message;
    }
    if (e is ModelStorageException) {
      return e.userMessage;
    }
    if (e is DeviceKeyAuthException) {
      return e.userMessage;
    }
    return e.toString();
  }

  @override
  void _logLoadFailure(ModelId id, Object e, StackTrace st) {
    if (e is ModelStorageException) {
      // Expected and already logged by the check: no stack trace.
      _log.info('[$id] Load skipped: $e');
      return;
    }
    if (e is ModelUnavailableException) {
      _log.warning(
        '[$id] Load failed: ${e.message} '
        'model=${e.modelName ?? id.name} detail=${e.detail}',
        e,
        st,
      );
      return;
    }
    _log.warning('[$id] Load failed: $e', e, st);
  }

  /// True when bytes already arrived and remaining work is extract / QNN
  /// start — not a hung 0% Play fetch. Do not use [ModelActivity.loading]
  /// alone: Android UI may flip to Loading after 2s with no ticks.
  @override
  bool _isLikelyNativeStart(ModelId id) {
    final status = state[id];
    if (status == null) {
      return false;
    }
    if (status.activity == ModelActivity.unpacking ||
        status.activity == ModelActivity.preparing ||
        status.activity == ModelActivity.compiling ||
        status.activity == ModelActivity.warmingUp) {
      return true;
    }
    if (status.progress >= 0.99) {
      return true;
    }
    if ((_lastKnownPct[id] ?? -1) >= 1) {
      return true;
    }
    return false;
  }
}
