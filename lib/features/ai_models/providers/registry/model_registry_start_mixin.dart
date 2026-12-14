part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

/// Starting a model natively: stall watch, Play pack fallback and clean-up.
mixin _ModelRegistryStartMixin on _$ModelRegistry, _ModelRegistryStateMixin {
  Duration _startModelStallTimeout(ModelId id) {
    return modelStartStallTimeout(
      id: id,
      isIos: Platform.isIOS,
      aiPackParked: _aiPackParked.contains(id),
      likelyNativeStart: _isLikelyNativeStart(id),
    );
  }

  @override
  Future<void> _stopNativeModelBestEffort(String modelName) async {
    if (_shouldSkipStopModelForBackground()) {
      _log.fine(
        '[registry] Skipping stopModel — app backgrounded (SDK policy)',
      );
      return;
    }
    try {
      await traceQlipCall(
        'stopModel',
        modelName,
        () => QlipSdk.stopModel(modelName: modelName),
      );
    } catch (_) {}
  }

  void _abandonInFlightStart(Future<void> pending) {
    unawaited(
      pending.catchError((Object _) {
        return;
      }),
    );
  }

  bool _shouldRetryPlayPackFromHuggingFace({
    required ModelId id,
    required Object error,
    required bool usedHfFallback,
    required String enginesPath,
  }) {
    if (!Platform.isAndroid || usedHfFallback) {
      return false;
    }
    if (!enginesPath.startsWith('aipack://')) {
      return false;
    }
    if (_isLikelyNativeStart(id)) {
      return false;
    }
    if (error is TimeoutException) {
      return true;
    }
    final msg = error.toString().toLowerCase();
    return msg.contains('aipack') ||
        msg.contains('asset pack') ||
        msg.contains('waiting_for');
  }

  Future<void> _invokeStartModel({
    required ModelConfig config,
    required String enginesPath,
    Map<String, dynamic>? startConfig,
    String? revision,
  }) async {
    final rev = revision ?? config.revision ?? 'main';
    if (Platform.isIOS) {
      startConfig = IosAppleAssets.withLocation(
        startConfig,
        modelType: config.modelType,
        revision: rev,
      );
    }
    if (config.devices != null) {
      await traceQlipCall(
        'startModel',
        config.modelName,
        () => QlipSdk.startModel(
          modelType: config.modelType,
          modelName: config.modelName,
          enginesPath: enginesPath,
          revision: rev,
          config: startConfig,
          devices: config.devices!,
        ),
      );
      return;
    }
    if (config.device != null) {
      await traceQlipCall(
        'startModel',
        config.modelName,
        () => QlipSdk.startModel(
          modelType: config.modelType,
          modelName: config.modelName,
          enginesPath: enginesPath,
          revision: rev,
          config: startConfig,
          device: config.device!,
        ),
      );
      return;
    }
    await traceQlipCall(
      'startModel',
      config.modelName,
      () => QlipSdk.startModel(
        modelType: config.modelType,
        modelName: config.modelName,
        enginesPath: enginesPath,
        revision: rev,
        config: startConfig,
      ),
    );
  }

  Future<void> _awaitStartWithStallWatch({
    required ModelId id,
    required Future<void> pending,
  }) async {
    _enginesPrepared.remove(id);
    while (true) {
      if (_baNetworkParked.contains(id)) {
        try {
          await pending.timeout(baNetworkParkPoll);
          return;
        } on TimeoutException {
          continue;
        }
      }
      // Compiling sends no progress and can take minutes on a fresh install
      // (Whisper ran >5 min on 10-04): never call it stalled. The SDK example
      // (vlm_voice_assistant) awaits startModel with no timeout at all.
      // NeuTTS sent nothing at all after `[asset] prepared` while it
      // compiled (10-04: killed at 5 min), so prepared counts as compiling.
      if (state[id]?.activity == ModelActivity.compiling ||
          _enginesPrepared.contains(id)) {
        try {
          await pending.timeout(_compilingPoll);
          return;
        } on TimeoutException {
          _lastProgressBeat[id] = DateTime.now();
          _log.info('[$id] still compiling — no stall timeout while compiling');
          // NeuTTS was silent for ~10 min after prepared on a cold load (no
          // status until its engine 1/3..3/3 + compiling 3/3 near the end,
          // 10-05), so the UI sat on "Loading…". 30 s silent = compiling (a
          // warm load finishes well inside that and keeps "Loading").
          final current = state[id];
          if (current != null &&
              current.isLoading &&
              current.activity == ModelActivity.loading) {
            _updateStatus(
              id,
              current.copyWith(activity: ModelActivity.compiling),
            );
          }
          continue;
        }
      }
      final stall = _startModelStallTimeout(id);
      final last = _lastProgressBeat[id] ?? DateTime.now();
      final elapsed = DateTime.now().difference(last);
      final remaining = stall - elapsed;
      if (remaining <= Duration.zero) {
        throw TimeoutException('startModel stalled for $id');
      }
      try {
        await pending.timeout(remaining);
        return;
      } on TimeoutException {
        final since = DateTime.now().difference(_lastProgressBeat[id] ?? last);
        if (since >= stall) {
          throw TimeoutException('startModel stalled for $id');
        }
      }
    }
  }

  Map<String, dynamic>? _stripAiPackKeys(Map<String, dynamic>? config) {
    final base = Map<String, dynamic>.of(config ?? const {});
    base.remove('aipack_release_tag');
    base.remove('aipack_fallback_repo');
    base.remove('aipack_fallback_revision');
    base.remove('aipack_park_grace_ms');
    base.remove('aipack_keep_pack');
    return base.isEmpty ? null : base;
  }
}
