import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_running_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/vas_model_sizes_provider.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/model_prefetch_progress.dart';

/// What the header ring is counting right now.
enum ModelDownloadRingPhase {
  /// Nothing to show.
  none,

  /// Voice models (everyone): what Noa needs to hear and talk.
  voice,

  /// Vision models (Halo only), downloaded after voice — after connect.
  vision,
}

/// Snapshot for the header download indicator (VAS-only).
class ModelPrefetchUiState {
  const ModelPrefetchUiState({
    this.aggregatePercent = 0,
    this.isComplete = false,
    this.isRunning = false,
    this.progressDetail = const PrefetchProgressDetail(),
    this.voiceDetail = const PrefetchProgressDetail(),
    this.visionDetail = const PrefetchProgressDetail(),
    this.visionActive = false,
  });

  final int aggregatePercent;
  final bool isComplete;
  final bool isRunning;

  final PrefetchProgressDetail progressDetail;

  /// Voice models only; percent out of their share.
  final PrefetchProgressDetail voiceDetail;

  /// Vision models only (session-skipped ones left out); percent out of
  /// their share.
  final PrefetchProgressDetail visionDetail;

  /// A vision model is downloading right now (not yet on disk).
  final bool visionActive;

  bool get shouldShowHeaderIndicator => !isComplete;

  /// Voice is usable: same rule Settings and setup use, or every voice
  /// model is on disk.
  bool get voiceDone => isComplete || voiceDetail.aggregatePercent >= 100;

  bool get visionDone => visionDetail.aggregatePercent >= 100;

  /// Voice first; vision only while it is actually downloading.
  ModelDownloadRingPhase get ringPhase {
    if (!voiceDone) {
      return ModelDownloadRingPhase.voice;
    }
    if (visionActive && !visionDone) {
      return ModelDownloadRingPhase.vision;
    }
    return ModelDownloadRingPhase.none;
  }
}

final modelPrefetchUiProvider = Provider<ModelPrefetchUiState>((ref) {
  final registry = ref.watch(modelRegistryProvider);
  final isRunning = ref.watch(modelPrefetchRunningProvider);
  final sizes = ref.watch(vasModelSizesProvider);
  // Rebuild when disk checkpoints are written (do not watch coordinator).
  ref.watch(modelPrefetchCheckpointRevisionProvider);
  final checkpoint = ModelPrefetchCheckpoint();

  final detail = ModelPrefetchProgress.buildDetail(
    registry: registry,
    checkpoint: checkpoint,
    sizeState: sizes,
  );

  final speech = VasCapability.isOnDeviceSpeechSupported();
  final voiceIds = VisionPipelineConfig.prefetchOrder(
    speechOnDevice: speech,
    includeVision: false,
  ).toSet();
  // Phone mode marks vision session-skipped: those never count.
  final visionIds = VisionPipelineConfig.prefetchOrder(speechOnDevice: speech)
      .where(
        (id) =>
            !voiceIds.contains(id) && !checkpoint.isVisionSessionSkipped(id),
      )
      .toSet();
  final visionActive = visionIds.any(
    (id) =>
        !checkpoint.isModelDiskCached(id) && (registry[id]?.isLoading ?? false),
  );

  return ModelPrefetchUiState(
    voiceDetail: ModelPrefetchProgress.buildDetail(
      registry: registry,
      checkpoint: checkpoint,
      sizeState: sizes,
      only: voiceIds,
    ),
    visionDetail: ModelPrefetchProgress.buildDetail(
      registry: registry,
      checkpoint: checkpoint,
      sizeState: sizes,
      only: visionIds,
    ),
    visionActive: visionActive,
    aggregatePercent: detail.aggregatePercent,
    isComplete: ModelPrefetchProgress.isComplete(
      checkpoint,
      registry: registry,
    ),
    isRunning: isRunning,
    progressDetail: detail,
  );
});
