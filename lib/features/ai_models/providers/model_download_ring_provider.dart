import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_ui_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_status_provider.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';

/// What the header download ring draws: one percent plus its voice / vision
/// parts.
class ModelDownloadRingState {
  const ModelDownloadRingState({required this.percent, required this.split});

  final int percent;
  final ConnectUiSplit split;
}

/// While the AI Models connect screen is open the ring uses that screen's
/// own numbers, so both always show the same percent. Otherwise a model
/// counts as done once it is on disk: off-session nothing loads it, and a
/// ring waiting for Ready would sit short of 100%.
final modelDownloadRingProvider = Provider<ModelDownloadRingState>((ref) {
  final registry = ref.watch(modelRegistryProvider);
  ref.watch(modelPrefetchCheckpointRevisionProvider);

  final connectScreenOpen = ref.watch(
    bluetoothStatusProvider.select(
      (s) => s.displayState == ModalDisplayState.aiModelLoading,
    ),
  );
  if (connectScreenOpen) {
    final mode = ref.watch(
      liveKitControllerProvider.select((s) => s.voiceSessionMode),
    );
    final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
      glasslessPhone: ref.watch(glasslessModeNotifierProvider),
      mode: mode,
    );
    final progress = SessionConnectModelGate.connectUiProgress(
      registry,
      mode,
      includeVision: includeVision,
      visionPrepActive: ref
          .read(imageSceneGateServiceProvider)
          .preparingForConnect,
    ).clamp(0.0, 1.0);
    return ModelDownloadRingState(
      percent: (progress * 100).round(),
      split: SessionConnectModelGate.connectUiSplitProgress(
        registry,
        SessionConnectModelGate.connectUiModelOrder(
          mode,
          includeVision: includeVision,
        ),
      ),
    );
  }

  // Vision only joins the ring once it is downloading; before that the ring
  // is voice alone, so it does not stop part-way and vanish.
  final phase = ref.watch(modelPrefetchUiProvider.select((s) => s.ringPhase));
  final checkpoint = ModelPrefetchCheckpoint();
  final order = VisionPipelineConfig.prefetchOrder(
    speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
    includeVision: phase == ModelDownloadRingPhase.vision,
  ).where((id) => !checkpoint.isVisionSessionSkipped(id)).toList();

  double fill(ModelId id) {
    final status = registry[id];
    if (checkpoint.isModelDiskCached(id) || (status?.isReady ?? false)) {
      return 1.0;
    }
    if (status?.isLoading ?? false) {
      return status!.progress.clamp(0.0, 0.99);
    }
    return 0.0;
  }

  final split = ConnectUiSplit.fromFills(order, [
    for (final id in order) fill(id),
  ]);
  final overall = split.overall;
  return ModelDownloadRingState(
    // Hold under 100 until every model is really there.
    percent: overall >= 1 ? 100 : (overall * 100).round().clamp(0, 99),
    split: split,
  );
});
