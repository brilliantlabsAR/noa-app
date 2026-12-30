import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/services/voice/voice_model_memory_policy.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Post–LiveKit-connect model gating — single source of truth.
///
/// Flow (all VAS modes):
///   1. BLE device connect
///   2. LiveKit token + room join (never blocked by models)
///   3. If **voice** session models are not ready → show connect UI
///   4. Voice pipeline + photo capture start when voice requirements are met
///
/// Halo + fullOnDevice: [includeVision] is true — download/load chrome and
/// the overall % include VLM / CLIP / Gemma. Hybrid / cloud / Phone pass
/// false so the bar stays voice-only.
abstract final class SessionConnectModelGate {
  SessionConnectModelGate._();

  static const _modelShortNames = {
    ModelId.vad: 'Voice Listener',
    ModelId.wakeWord: 'Hey Noa',
    ModelId.whisper: 'Speech-to-Text',
    ModelId.speakerId: 'Voice Profile',
    ModelId.nemotronDiarization: 'Speaker Split',
    ModelId.glinerel: 'Memory Tags',
    ModelId.tts: 'AI Voice',
    ModelId.vlm: 'Vision Model',
    ModelId.imageEmbedding: 'Scene Gate',
    ModelId.textEmbedding: 'Caption Embedding',
  };

  /// Resolve activity for UI — registry activity wins; never invent Ready.
  static ModelActivity resolveActivity(
    ModelId id,
    ModelStatus? status, {
    required bool onDisk,
  }) {
    if (status == null) {
      return ModelActivity.none;
    }
    if (status.hasError) {
      return ModelActivity.none;
    }
    if (status.isReady) {
      return ModelActivity.none;
    }
    if (status.activity != ModelActivity.none) {
      return status.activity;
    }
    // Legacy / transient: derive only while loading without activity set.
    // Never invent Compiling — iOS gets that from SDK ModelLoadPhase.
    if (status.isLoading) {
      if (status.progress >= 0.99) {
        return ModelActivity.loading;
      }
      if (status.progress > 0 && !onDisk) {
        return ModelActivity.downloading;
      }
      return onDisk ? ModelActivity.loading : ModelActivity.downloading;
    }
    return ModelActivity.none;
  }

  /// Checklist row detail — activity text only (no %).
  ///
  /// Pair with [connectUiModelDetailProgress] so % ticks do not remount the
  /// activity label.
  static String connectUiModelDetail(
    ModelId id,
    ModelStatus? status, {
    required bool onDisk,
    required bool satisfied,
    required bool isFocus,
  }) {
    if (status?.hasError == true) {
      return 'Error';
    }
    if (satisfied) {
      return 'Ready';
    }
    if (!isFocus) {
      if (onDisk) {
        return 'On device';
      }
      return 'Waiting';
    }
    final activity = resolveActivity(id, status, onDisk: onDisk);
    final engines = _engineSuffix(status);
    switch (activity) {
      case ModelActivity.downloading:
        return 'Downloading…';
      case ModelActivity.unpacking:
        return 'Unpacking…$engines';
      case ModelActivity.preparing:
        return 'Preparing…$engines';
      case ModelActivity.compiling:
        return 'Compiling…$engines';
      case ModelActivity.waitingForWifi:
        return 'Waiting for Wi-Fi…';
      case ModelActivity.waitingForConfirmation:
        return 'Confirm download…';
      case ModelActivity.waitingForNetwork:
        return 'Waiting for network…';
      case ModelActivity.retrying:
        return 'Retrying…';
      case ModelActivity.loading:
        return 'Loading…$engines';
      case ModelActivity.warmingUp:
        return 'Warming up…';
      case ModelActivity.unloading:
        return 'Unloading…';
      case ModelActivity.none:
        break;
    }
    if (onDisk) {
      if (isFocus) {
        return 'Loading…';
      }
      if (id == ModelId.vlm ||
          id == ModelId.imageEmbedding ||
          id == ModelId.textEmbedding) {
        return 'Queued';
      }
      return 'On device';
    }
    if (isFocus) {
      return 'Downloading…';
    }
    return 'Waiting';
  }

  /// Percent for the focused downloading row — null when N/A.
  static String? connectUiModelDetailProgress(
    ModelId id,
    ModelStatus? status, {
    required bool onDisk,
    required bool satisfied,
    required bool isFocus,
  }) {
    if (!isFocus || satisfied || status?.hasError == true) {
      return null;
    }
    final activity = resolveActivity(id, status, onDisk: onDisk);
    if (activity != ModelActivity.downloading) {
      return null;
    }
    final p = status?.progress ?? 0;
    if (p <= 0) {
      return null;
    }
    return '${(p * 100).round().clamp(0, 99)}%';
  }

  static String _engineSuffix(ModelStatus? status) {
    final count = status?.engineCount ?? 0;
    final index = status?.engineIndex;
    if (count > 0 && index != null) {
      return ' $index/$count';
    }
    return '';
  }

  /// Stable phase headline — activity + model, never includes %.
  static String _phaseHeadlineFor(
    ModelId id,
    ModelActivity activity, {
    ModelStatus? status,
  }) {
    final name = _modelShortNames[id] ?? 'AI model';
    final engines = _engineSuffix(status);
    switch (activity) {
      case ModelActivity.downloading:
        return 'Downloading $name…';
      case ModelActivity.unpacking:
        return 'Unpacking $name…$engines';
      case ModelActivity.preparing:
        return 'Preparing $name…$engines';
      case ModelActivity.compiling:
        return 'Compiling $name…$engines';
      case ModelActivity.waitingForWifi:
        return 'Waiting for Wi-Fi to download $name…';
      case ModelActivity.waitingForConfirmation:
        return 'Confirm cellular download of $name…';
      case ModelActivity.waitingForNetwork:
        return 'Waiting for network to download $name…';
      case ModelActivity.retrying:
        // Apple BA emits `retrying` on first-pack attach failures / stall
        // recovery — not necessarily a Wi‑Fi↔cellular change.
        return 'Retrying $name download…';
      case ModelActivity.loading:
        return 'Loading $name…$engines';
      case ModelActivity.warmingUp:
        return 'Warming up $name…';
      case ModelActivity.unloading:
        return 'Unloading $name…';
      case ModelActivity.none:
        return 'Preparing $name…';
    }
  }

  /// Percent for the status line — null when not downloading with progress.
  static String? _phaseProgressLabelFor(
    ModelActivity activity,
    double progress, {
    ModelStatus? status,
  }) {
    if (activity != ModelActivity.downloading || progress <= 0) {
      return null;
    }
    return '${(progress * 100).round().clamp(0, 99)}%';
  }

  static bool shouldIncludeVisionOnConnect({
    required bool glasslessPhone,
    required VoiceSessionMode mode,
  }) {
    if (glasslessPhone) {
      return false;
    }
    if (mode != VoiceSessionMode.fullOnDevice &&
        !VlmCapability.runsWithOwnKey) {
      return false;
    }
    return VisionPipelineConfig.captionEnabled;
  }

  /// Models shown in the connect-time download/load UI (voice + optional vision).
  /// Connect status while CLIP/Gemma start + park (first run compiles).
  static const String visionPrepLabel = 'Preparing vision…';

  static List<ModelId> connectUiModelOrder(
    VoiceSessionMode mode, {
    bool includeVision = true,
  }) {
    switch (mode) {
      case VoiceSessionMode.hybridListening:
        return VisionPipelineConfig.prefetchOrder(
          speechOnDevice: false,
          includeVision: includeVision,
        );
      case VoiceSessionMode.fullOnDevice:
        return VisionPipelineConfig.prefetchOrder(
          speechOnDevice: true,
          includeVision: includeVision,
        );
    }
  }

  /// Voice models must be resident ([isReady]).
  ///
  /// Vision (Halo + full + captions):
  /// - VLM: Ready, session-skipped, **or disk-cached**.
  ///   Disk = download finished — connect may speak without waiting for NPU
  ///   compile. Missing disk = must finish download before speak/start.
  /// - CLIP/Gemma: session-skipped, Ready, or disk-cached after VLM disk/Ready.
  static bool isConnectModelSatisfied(
    ModelId id,
    ModelRegistryState registry,
    ModelPrefetchCheckpoint checkpoint,
  ) {
    if (registry[id]?.isReady ?? false) {
      return true;
    }
    if (kVasPhase2GateModelIds.contains(id) ||
        kVasListeningGateModelIds.contains(id)) {
      return false;
    }
    // Notes model: resident like the voice models, so a note pressed right
    // after connect is live at once and its compile never lands in a live
    // conversation. On disk is not enough — connect waits for Ready. A
    // failed start must not block voice (notes fall back to clips; the row
    // shows Error with Retry), so an errored model counts as done here.
    // Memory tags (GLiNEREL): same rule. A failed start never
    // blocks voice; notes and conversations then go without on-device tags.
    if (id == ModelId.nemotronDiarization || id == ModelId.glinerel) {
      return registry[id]?.hasError ?? false;
    }

    if (id == ModelId.vlm) {
      if (checkpoint.isVisionSessionSkipped(id)) {
        return true;
      }
      if (!VisionPipelineConfig.captionEnabled ||
          !VlmCapability.isPlatformVlmCapable) {
        return true;
      }
      // Download gate only — do not require NPU Ready.
      return checkpoint.isModelDiskCached(id);
    }

    if (id == ModelId.imageEmbedding || id == ModelId.textEmbedding) {
      if (checkpoint.isVisionSessionSkipped(id)) {
        return true;
      }
      final vlmDone =
          (registry[ModelId.vlm]?.isReady ?? false) ||
          checkpoint.isVisionSessionSkipped(ModelId.vlm) ||
          checkpoint.isModelDiskCached(ModelId.vlm);
      if (!vlmDone) {
        return false;
      }
      return VisionPipelineConfig.isPrefetchModelSatisfied(
        id,
        checkpoint.isModelDiskCached,
        isSessionSkipped: checkpoint.isVisionSessionSkipped,
      );
    }

    return VisionPipelineConfig.isPrefetchModelSatisfied(
      id,
      checkpoint.isModelDiskCached,
      isSessionSkipped: checkpoint.isVisionSessionSkipped,
    );
  }

  /// Whether the session pipeline may start.
  ///
  /// Pass [includeVision]: false for phone / soft-attach voice-only.
  /// Pass [includeVision]: true on Halo+full so **VLM disk download** (and
  /// CLIP/Gemma disk) finish before speak — not full NPU warm when cached.
  static bool isVoicePipelineReady(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
  }) {
    if (!VoiceModelMemoryPolicy.sessionModelsReady(registry, mode)) {
      return false;
    }
    final checkpoint = ModelPrefetchCheckpoint();
    for (final id in connectUiModelOrder(mode, includeVision: includeVision)) {
      if (!isConnectModelSatisfied(id, registry, checkpoint)) {
        return false;
      }
    }
    return true;
  }

  /// Completes when [isVoicePipelineReady] becomes true, or [timeout] elapses.
  ///
  /// Event-driven via [modelRegistryProvider] (no sleep polling). Returns
  /// `false` on timeout, unmount, or [shouldAbort].
  static Future<bool> waitUntilVoicePipelineReady(
    Ref ref, {
    required VoiceSessionMode mode,
    bool includeVision = true,
    Duration timeout = const Duration(seconds: 45),
    bool Function()? shouldAbort,
  }) async {
    bool readyNow() {
      return isVoicePipelineReady(
        ref.read(modelRegistryProvider),
        mode,
        includeVision: includeVision,
      );
    }

    if (!ref.mounted || shouldAbort?.call() == true) {
      return false;
    }
    if (readyNow()) {
      return true;
    }

    final completer = Completer<bool>();
    final timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.complete(false);
      }
    });
    final sub = ref.listen<ModelRegistryState>(modelRegistryProvider, (
      _,
      next,
    ) {
      if (completer.isCompleted) {
        return;
      }
      if (!ref.mounted || shouldAbort?.call() == true) {
        completer.complete(false);
        return;
      }
      if (isVoicePipelineReady(next, mode, includeVision: includeVision)) {
        completer.complete(true);
      }
    }, fireImmediately: true);
    try {
      return await completer.future;
    } finally {
      timer.cancel();
      sub.close();
    }
  }

  /// Whether connect-time model UI should be shown after LiveKit is connected.
  static bool shouldShowConnectModelUi(
    VoiceSessionMode mode,
    ModelRegistryState registry, {
    bool includeVision = true,
  }) {
    return !isVoicePipelineReady(registry, mode, includeVision: includeVision);
  }

  /// Session models still need network download (show download block after NOA).
  static bool connectUiIsDownloadPhase(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
  }) {
    if (!shouldShowConnectModelUi(
      mode,
      registry,
      includeVision: includeVision,
    )) {
      return false;
    }
    final checkpoint = ModelPrefetchCheckpoint();
    for (final id in connectUiModelOrder(mode, includeVision: includeVision)) {
      if (isConnectModelSatisfied(id, registry, checkpoint)) {
        continue;
      }
      if (!VisionPipelineConfig.isPrefetchModelSatisfied(
        id,
        checkpoint.isModelDiskCached,
        isSessionSkipped: checkpoint.isVisionSessionSkipped,
      )) {
        return true;
      }
    }
    return false;
  }

  /// Session artifacts on disk but not loaded into memory (show load block).
  static bool connectUiIsLoadPhase(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
  }) {
    return shouldShowConnectModelUi(
          mode,
          registry,
          includeVision: includeVision,
        ) &&
        !connectUiIsDownloadPhase(registry, mode, includeVision: includeVision);
  }

  /// Model the connect UI should highlight / describe right now.
  ///
  /// Prefers an in-flight download/load over earlier voice models that were
  /// OOM-unloaded (disk kept, phase idle) so the UI never sticks on
  /// "Speech-to-Text" while AI Voice or later steps are actually running.
  static ModelId? connectUiFocusModelId(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    final order = connectUiModelOrder(mode, includeVision: includeVision);
    return connectUiFocusModelIdForOrder(
      registry,
      order,
      checkpoint: checkpoint,
    );
  }

  /// Focus model for an explicit order list (checklist / settings panels).
  static ModelId? connectUiFocusModelIdForOrder(
    ModelRegistryState registry,
    List<ModelId> order, {
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    if (order.isEmpty) {
      return null;
    }
    final cp = checkpoint ?? ModelPrefetchCheckpoint();

    // 1) First in-list model that is loading — checklist stays 1 → 2 → 3.
    for (final id in order) {
      final s = registry[id];
      if (s?.isLoading == true || s?.activity == ModelActivity.unloading) {
        return id;
      }
    }

    // 2) Next model that still needs a network fetch.
    for (final id in order) {
      if (isConnectModelSatisfied(id, registry, cp)) {
        continue;
      }
      if (registry[id]?.hasError == true) {
        return id;
      }
      if (!cp.isModelDiskCached(id)) {
        return id;
      }
    }

    // 3) Next resident load — skip OOM-deferred (on disk, idle) while later
    //    work remains; surface them again for end-of-sequence resident reload.
    for (var i = 0; i < order.length; i++) {
      final id = order[i];
      if (isConnectModelSatisfied(id, registry, cp)) {
        continue;
      }
      if (registry[id]?.hasError == true) {
        return id;
      }
      if (cp.isModelDiskCached(id) &&
          _hasLaterUnresolvedWork(order, i, registry, cp)) {
        continue;
      }
      return id;
    }
    return null;
  }

  /// Index of the focused model in [order], or null when the checklist is done.
  static int? connectUiFocusStepIndex(
    ModelRegistryState registry,
    List<ModelId> order, {
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    final focus = connectUiFocusModelIdForOrder(
      registry,
      order,
      checkpoint: checkpoint,
    );
    if (focus == null) {
      return null;
    }
    final index = order.indexOf(focus);
    return index >= 0 ? index : null;
  }

  /// Weighted 0–1 progress for connect UI across [connectUiModelOrder].
  ///
  /// Halo fullOnDevice ([includeVision] true): voice **and** vision share the
  /// bar — 100% only when that whole list is satisfied. Phone / hybrid keep
  /// [includeVision] false so vision cannot inflate or finish the bar early.
  static double connectUiProgress(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
    bool visionPrepActive = false,
  }) {
    if (isVoicePipelineReady(registry, mode, includeVision: includeVision)) {
      // CLIP/Gemma start outside the registry; hold under 100% meanwhile.
      return visionPrepActive ? 0.99 : 1.0;
    }
    return connectUiWeightedProgress(
      registry,
      connectUiModelOrder(mode, includeVision: includeVision),
    );
  }

  /// Average 0–1 across [order]. Caps at 0.99 until the caller marks ready.
  static double connectUiWeightedProgress(
    ModelRegistryState registry,
    List<ModelId> order,
  ) {
    if (order.isEmpty) {
      return 1.0;
    }
    final checkpoint = ModelPrefetchCheckpoint();
    var ready = 0.0;
    for (var i = 0; i < order.length; i++) {
      ready += _connectUiModelFill(order, i, registry, checkpoint);
    }
    return (ready / order.length).clamp(0.0, 0.99);
  }

  /// [connectUiWeightedProgress] cut into a voice and a vision part, for the
  /// header ring. Same per-model rule, so the totals match the connect UI.
  static ConnectUiSplit connectUiSplitProgress(
    ModelRegistryState registry,
    List<ModelId> order,
  ) {
    final checkpoint = ModelPrefetchCheckpoint();
    return ConnectUiSplit.fromFills(order, [
      for (var i = 0; i < order.length; i++)
        _connectUiModelFill(order, i, registry, checkpoint),
    ]);
  }

  /// How much of one connect UI step is done, 0–1.
  static double _connectUiModelFill(
    List<ModelId> order,
    int index,
    ModelRegistryState registry,
    ModelPrefetchCheckpoint checkpoint,
  ) {
    final id = order[index];
    if (isConnectModelSatisfied(id, registry, checkpoint)) {
      return 1.0;
    }
    final status = registry[id];
    if (status?.isLoading == true) {
      // Real progress only — never fake mid-download completion.
      return status!.progress.clamp(0.0, 0.99);
    }
    // OOM-unloaded (disk kept) while a later step is still unresolved:
    // count complete for the bar so it tracks the active model, not Whisper.
    if (checkpoint.isModelDiskCached(id) &&
        _hasLaterUnresolvedWork(order, index, registry, checkpoint)) {
      return 1.0;
    }
    return 0.0;
  }

  /// Combined phase string for logs / Bluetooth currentPhase.
  ///
  /// UI should prefer [connectUiPhaseHeadline] + [connectUiPhaseProgressLabel]
  /// so % ticks do not remount the headline.
  static String connectUiPhaseLabel(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
    bool visionPrepActive = false,
  }) {
    final parts = _connectUiPhaseParts(
      registry,
      mode,
      includeVision: includeVision,
      visionPrepActive: visionPrepActive,
    );
    if (parts.progressLabel == null) {
      return parts.headline;
    }
    return '${parts.headline} ${parts.progressLabel}';
  }

  /// Stable status headline (no %). AnimatedSwitcher should key on this only.
  static String connectUiPhaseHeadline(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
    bool visionPrepActive = false,
  }) {
    return _connectUiPhaseParts(
      registry,
      mode,
      includeVision: includeVision,
      visionPrepActive: visionPrepActive,
    ).headline;
  }

  /// Percent / bytes beside the headline — updates without remounting phase text.
  static String? connectUiPhaseProgressLabel(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    bool includeVision = true,
    bool visionPrepActive = false,
  }) {
    return _connectUiPhaseParts(
      registry,
      mode,
      includeVision: includeVision,
      visionPrepActive: visionPrepActive,
    ).progressLabel;
  }

  static ({String headline, String? progressLabel}) _connectUiPhaseParts(
    ModelRegistryState registry,
    VoiceSessionMode mode, {
    required bool includeVision,
    bool visionPrepActive = false,
  }) {
    final checkpoint = ModelPrefetchCheckpoint();
    final focus = connectUiFocusModelId(
      registry,
      mode,
      includeVision: includeVision,
      checkpoint: checkpoint,
    );
    if (focus == null) {
      if (visionPrepActive) {
        return (headline: visionPrepLabel, progressLabel: null);
      }
      return (headline: 'Preparing voice listener…', progressLabel: null);
    }
    final onDisk = checkpoint.isModelDiskCached(focus);
    final status = registry[focus];
    final activity = resolveActivity(focus, status, onDisk: onDisk);
    final progress = status?.progress ?? 0;
    return (
      headline: _phaseHeadlineFor(focus, activity, status: status),
      progressLabel: _phaseProgressLabelFor(activity, progress, status: status),
    );
  }

  /// True when a later model still needs download, load, or is in-flight.
  static bool _hasLaterUnresolvedWork(
    List<ModelId> order,
    int index,
    ModelRegistryState registry,
    ModelPrefetchCheckpoint checkpoint,
  ) {
    for (var j = index + 1; j < order.length; j++) {
      final later = order[j];
      if (registry[later]?.isLoading == true) {
        return true;
      }
      if (isConnectModelSatisfied(later, registry, checkpoint)) {
        continue;
      }
      return true;
    }
    return false;
  }
}

/// Connect UI progress in two parts: voice steps, then vision steps.
///
/// [voiceShare] is the voice steps' share of the ring (7 voice of 10 steps =
/// 0.7). [voiceFill] / [visionFill] are 0–1 within each part.
class ConnectUiSplit {
  const ConnectUiSplit({
    required this.voiceShare,
    required this.voiceFill,
    required this.visionFill,
  });

  /// [fills] holds one 0–1 value per entry of [order].
  factory ConnectUiSplit.fromFills(List<ModelId> order, List<double> fills) {
    var voiceCount = 0;
    var visionCount = 0;
    var voiceDone = 0.0;
    var visionDone = 0.0;
    for (var i = 0; i < order.length; i++) {
      final fill = fills[i].clamp(0.0, 1.0);
      if (visionModelIds.contains(order[i])) {
        visionCount++;
        visionDone += fill;
      } else {
        voiceCount++;
        voiceDone += fill;
      }
    }
    final total = voiceCount + visionCount;
    if (total == 0) {
      return const ConnectUiSplit(voiceShare: 1, voiceFill: 1, visionFill: 1);
    }
    return ConnectUiSplit(
      voiceShare: voiceCount / total,
      voiceFill: voiceCount == 0 ? 1 : voiceDone / voiceCount,
      visionFill: visionCount == 0 ? 1 : visionDone / visionCount,
    );
  }

  /// Steps drawn in the vision part of the ring.
  static const Set<ModelId> visionModelIds = {
    ModelId.vlm,
    ModelId.imageEmbedding,
    ModelId.textEmbedding,
  };

  final double voiceShare;
  final double voiceFill;
  final double visionFill;

  bool get hasVision => voiceShare < 1;

  /// Whole ring, 0–1. Matches [SessionConnectModelGate.connectUiWeightedProgress]
  /// before its 0.99 cap.
  double get overall => voiceShare * voiceFill + (1 - voiceShare) * visionFill;
}
