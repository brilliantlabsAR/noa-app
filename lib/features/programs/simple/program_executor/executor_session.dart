part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Run session helpers: voice surface, model waits and the Halo running / result screens.
extension on SimpleProgramExecutor {
  /// Keeps mini-app overlay / mic interrupt active until on-device voice work
  /// (mic capture, Whisper STT, TTS + model swap) fully finishes.
  ///
  /// Scoped to [SimpleProgramExecutor] teardown only — does not affect LiveKit,
  /// Genesis, or encounter flows except via shared [TtsAudioService] mutex.
  Future<void> _awaitProgramVoiceSurfaceIdle() async {
    await _waitForModelNotLoading(ModelId.whisper);
    await _waitForModelNotLoading(ModelId.tts);

    // VAS live STT (Genesis / encounter forms) — mini-app graph STT does not
    // use this, but wait defensively if accumulation is still active.
    await _pollUntil(
      label: 'sttAudioService',
      condition: () => !ref.read(sttAudioServiceProvider),
      timeout: const Duration(seconds: 120),
    );

    if (ref.read(ttsAudioServiceProvider)) {
      try {
        await ref.read(ttsAudioServiceProvider.notifier).waitForCompletion();
      } catch (e, st) {
        _log.warning(
          '[Executor] waitForCompletion before overlay release: $e',
          e,
          st,
        );
      }
    }
  }

  Future<void> _waitForModelNotLoading(ModelId id) async {
    await _pollUntil(
      label: 'model:$id',
      condition: () {
        final entry = ref.read(modelRegistryProvider)[id];
        return entry == null || !entry.isLoading;
      },
      timeout: const Duration(seconds: 120),
    );
  }

  Future<void> _pollUntil({
    required String label,
    required bool Function() condition,
    required Duration timeout,
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (!condition()) {
      if (!ref.mounted) {
        return;
      }
      if (DateTime.now().isAfter(deadline)) {
        _log.warning('[Executor] Timed out waiting for $label');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  /// Ends [simpleExecutionStateNotifier] running state after voice surface idle.
  Future<void> _endProgramExecutionSession() async {
    ref.read(miniappWebhookCoordinatorProvider).cancelAll();
    // Release HUD / overlay immediately — do not block the Play button on TTS drain.
    ref.read(simpleExecutionStateNotifierProvider.notifier).resetExecution();
    ref
        .read(simpleExecutionStateNotifierProvider.notifier)
        .setCurrentNode(null);

    try {
      await _awaitProgramVoiceSurfaceIdle();
    } catch (e, st) {
      _log.warning('[Executor] Voice surface idle wait failed: $e', e, st);
    }
    await _restoreHaloAfterProgram();
  }

  Future<void> _showProgramRunningOnHalo(String programId) async {
    if (ref.read(deviceControllerProvider).device == null) {
      return;
    }
    final program = ref.read(programByIdProvider(programId));
    final name = program?.name.trim();
    try {
      await ref
          .read(displayControllerProvider.notifier)
          .showProgramRunningStatus(name ?? '');
    } catch (e) {
      _log.warning('[Executor] showProgramRunningStatus failed: $e');
    }
  }

  Future<void> _restoreHaloAfterProgram() async {
    if (ref.read(deviceControllerProvider).device == null) {
      return;
    }
    // Both session modes return to the capturing hint, matching the LiveKit
    // VoiceSessionBehavior overlay-exit routing.
    try {
      await ref
          .read(displayControllerProvider.notifier)
          .restoreAfterProgramExit(vasCapturingMode: true);
    } catch (e) {
      _log.warning('[Executor] restoreAfterProgramExit failed: $e');
    }
  }

  /// Maps legacy [frame_display] nodes onto [deviceControl] + display category.
  SimpleNode _normalizeDeviceNode(SimpleNode node) {
    if (node.type != LegacyNodeTypeIds.frameDisplay) {
      return node;
    }
    final cfg = Map<String, dynamic>.from(node.config);
    cfg.putIfAbsent(
      NodeFieldKeys.category,
      () => NodeConfigValues.categoryDisplay,
    );
    cfg.putIfAbsent(
      NodeFieldKeys.displayAction,
      () => NodeConfigValues.displayShowText,
    );
    return node.copyWith(type: NodeTypeIds.deviceControl, config: cfg);
  }

  /// An app with no Show on Glasses step shows its final image on Halo
  /// (a generated image or a camera photo), else its final text, unless its
  /// "Show result on Halo" switch is off. Apps with a display step keep
  /// exactly what the user built.
  Future<void> _showResultOnHaloIfNoDisplayStep(
    String programId,
    SimpleGraph graph,
    _CancelToken token, {
    Uint8List? image,
    String? text,
  }) async {
    if (!MiniAppHaloResultPref.isOn(programId)) {
      return;
    }
    // A webhook app goes straight back to waiting for its next call; holding
    // a result image here would drop calls that arrive meanwhile.
    if (_webhookTriggerIndex(graph.topologicalOrder, graph) >= 0) {
      return;
    }
    final hasDisplayStep = graph.byId.values.any((n) {
      final normalized = ProgramConstants.normalizeNodePayload(
        n.type,
        n.config,
      );
      return normalized.type == NodeTypeIds.deviceControl &&
          normalized.config[NodeFieldKeys.category] == 'display';
    });
    if (hasDisplayStep) {
      return;
    }
    token.throwIfCancelled();
    if (image != null) {
      await _deviceExecutor.showResultImage(
        image,
        cancelled: () => token.isCancelled,
      );
      return;
    }
    if (text != null) {
      await _deviceExecutor.showResultText(
        text,
        cancelled: () => token.isCancelled,
      );
    }
  }
}
