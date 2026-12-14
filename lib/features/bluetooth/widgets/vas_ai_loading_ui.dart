import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/vas_model_display_info.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/bluetooth/widgets/halo_setup_progress_panel.dart';
import 'package:noa/features/bluetooth/widgets/model_live_download_bytes.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Copy + checklist mapping for connect-time VAS model UI.
abstract final class VasAiLoadingUi {
  static const String downloadTitle = 'Downloading AI Models';
  static const String loadTitle = 'Getting AI Ready';
  static const String downloadSubtitle =
      'First launch only — instant next time';
  static const String loadSubtitle = 'Loading models into memory…';

  /// One keep-open line — shown at the top like enrollment’s take counter.
  /// Do not also put this in the footer (that duplicated the same warning).
  static const String keepOpenHint = 'Keep the app open until this finishes.';

  static const String downloadFooter = keepOpenHint;
  static const String loadFooter = keepOpenHint;

  /// True when artifacts still need to be fetched from the network.
  static bool isDownloadPhase(ModelPrefetchCheckpoint checkpoint) {
    return !checkpoint.isPrefetchCompleteForCurrentRevision;
  }

  static List<ModelId> modelOrder({
    required bool includeVlm,
    bool? speechOnDevice,
  }) {
    final speech = speechOnDevice ?? VasCapability.isOnDeviceSpeechSupported();
    if (!speech) {
      return List<ModelId>.from(kVasListeningPrefetchModelOrder);
    }
    if (!includeVlm) {
      return List<ModelId>.from(kVasVoicePrefetchModelOrder);
    }
    return VisionPipelineConfig.prefetchOrder(speechOnDevice: true);
  }

  static String subtitleFor({
    required bool downloadPhase,
    required ModelRegistryState registry,
    required String? phaseLabel,
  }) {
    // Live Downloading/Loading/Compiling copy belongs in [status], not here.
    return keepOpenHint;
  }

  /// Compact status under the keep-open line (enrollment uses “Speak now…”).
  static String? statusFor(String? phaseLabel) {
    if (phaseLabel == null || phaseLabel.isEmpty) {
      return null;
    }
    return phaseLabel;
  }

  static String stepCountLabel(
    ModelRegistryState registry,
    List<ModelId> order, {
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    final cp = checkpoint ?? ModelPrefetchCheckpoint();
    final ready = order
        .where(
          (id) =>
              SessionConnectModelGate.isConnectModelSatisfied(id, registry, cp),
        )
        .length;
    return '$ready of ${order.length} ready';
  }

  static String registryFingerprint(
    ModelRegistryState registry,
    List<ModelId> order,
  ) {
    final buffer = StringBuffer();
    for (final id in order) {
      final status = registry[id];
      final pct = ((status?.progress ?? 0) * 100).round();
      buffer
        ..write(id.name)
        ..write(':')
        ..write(status?.activity.index ?? -1)
        ..write(':')
        ..write(status?.phase.index ?? -1)
        ..write(':')
        ..write(pct)
        ..write(':')
        ..write(status?.engineIndex ?? 0)
        ..write(':')
        ..write(status?.engineCount ?? 0)
        ..write(':')
        ..write(status?.hasError == true ? '1' : '0')
        ..write('|');
    }
    return buffer.toString();
  }

  static int errorCount(ModelRegistryState registry, List<ModelId> order) {
    return order.where((id) => registry[id]?.hasError == true).length;
  }

  /// Top banner copy when at least one model failed.
  static String errorBannerMessage(
    ModelRegistryState registry,
    List<ModelId> order,
  ) {
    final failed = [
      for (final id in order)
        if (registry[id]?.hasError == true) VasModelDisplayInfo.labelOf(id),
    ];
    if (failed.isEmpty) {
      return 'AI model failed — retry below';
    }
    if (failed.length == 1) {
      return '${failed.first} failed — tap Retry on that row';
    }
    return '${failed.length} models failed — Retry each row or Reload all';
  }

  static int? activeStepIndex(
    ModelRegistryState registry,
    List<ModelId> order, {
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    return SessionConnectModelGate.connectUiFocusStepIndex(
      registry,
      order,
      checkpoint: checkpoint,
    );
  }

  static List<HaloSetupStepItem> stepsFor(
    ModelRegistryState registry,
    List<ModelId> order, {
    ModelPrefetchCheckpoint? checkpoint,
    void Function(ModelId id)? onRetryModel,
  }) {
    final cp = checkpoint ?? ModelPrefetchCheckpoint();
    final active = activeStepIndex(registry, order, checkpoint: cp);
    final infos = {
      for (final info in vasModelDisplayInfosForTier()) info.id: info,
    };

    return [
      for (var i = 0; i < order.length; i++)
        _stepItem(
          order[i],
          i,
          active,
          registry,
          infos[order[i]]!,
          checkpoint: cp,
          onRetryModel: onRetryModel,
        ),
    ];
  }

  static HaloSetupStepItem _stepItem(
    ModelId id,
    int index,
    int? activeIndex,
    ModelRegistryState registry,
    VasModelDisplayInfo info, {
    required ModelPrefetchCheckpoint checkpoint,
    void Function(ModelId id)? onRetryModel,
  }) {
    final status = registry[id];
    final onDisk = checkpoint.isModelDiskCached(id);
    final satisfied = SessionConnectModelGate.isConnectModelSatisfied(
      id,
      registry,
      checkpoint,
    );
    final isFocus = index == activeIndex;
    final stepStatus = _statusForStep(
      id,
      index,
      activeIndex,
      registry,
      checkpoint: checkpoint,
    );

    double? rowProgress;
    if (isFocus && !satisfied && status?.hasError != true) {
      final p = status?.progress ?? 0;
      if (p > 0) {
        rowProgress = p.clamp(0.0, 1.0);
      }
    }

    return HaloSetupStepItem(
      label: info.label,
      icon: info.icon,
      status: stepStatus,
      detail: SessionConnectModelGate.connectUiModelDetail(
        id,
        status,
        onDisk: onDisk,
        satisfied: satisfied,
        isFocus: isFocus,
      ),
      detailProgressLabel: SessionConnectModelGate.connectUiModelDetailProgress(
        id,
        status,
        onDisk: onDisk,
        satisfied: satisfied,
        isFocus: isFocus,
      ),
      detailProgressChild: isFocus && !satisfied && status?.hasError != true
          ? ModelLiveDownloadBytes(modelId: id)
          : null,
      rowProgress: rowProgress,
      onRetry: stepStatus == HaloSetupStepStatus.error && onRetryModel != null
          ? () => onRetryModel(id)
          : null,
    );
  }

  static bool hasError(ModelRegistryState registry, List<ModelId> order) {
    return errorCount(registry, order) > 0;
  }

  /// Registry-truthful step status — never mark OOM-unloaded models Ready
  /// just because focus jumped ahead to TTS/vision.
  static HaloSetupStepStatus _statusForStep(
    ModelId id,
    int index,
    int? activeIndex,
    ModelRegistryState registry, {
    required ModelPrefetchCheckpoint checkpoint,
  }) {
    if (registry[id]?.hasError == true) {
      return HaloSetupStepStatus.error;
    }
    if (SessionConnectModelGate.isConnectModelSatisfied(
      id,
      registry,
      checkpoint,
    )) {
      return HaloSetupStepStatus.complete;
    }
    // One active row in list order — parallel SDK work must not light 1, 3, 4.
    if (index == activeIndex) {
      return HaloSetupStepStatus.active;
    }
    return HaloSetupStepStatus.pending;
  }

  /// Headline + optional % for the panel status line (anti-flicker).
  static ({String? phase, String? progressLabel}) statusPartsFor({
    required ModelRegistryState registry,
    required VoiceSessionMode mode,
    required bool includeVision,
    required bool hideStatus,
    bool visionPrepActive = false,
  }) {
    if (hideStatus) {
      return (phase: null, progressLabel: null);
    }
    return (
      phase: SessionConnectModelGate.connectUiPhaseHeadline(
        registry,
        mode,
        includeVision: includeVision,
        visionPrepActive: visionPrepActive,
      ),
      progressLabel: SessionConnectModelGate.connectUiPhaseProgressLabel(
        registry,
        mode,
        includeVision: includeVision,
        visionPrepActive: visionPrepActive,
      ),
    );
  }
}
