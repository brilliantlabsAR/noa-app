import 'package:flutter/foundation.dart';
import 'package:noa/core/utils/glinerel_voice_model.dart';
import 'package:noa/core/utils/image_scene_gate_capability.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';

/// Vision pipeline tier (default: caption + CLIP + Gemma).
enum VlmPipelineTier {
  /// Assistant receives raw `user_image` during conversing — no on-device vision.
  rawOnly,

  /// On-device VLM caption + MobileCLIP scene gate (no Gemma).
  captionClip,

  /// VLM + MobileCLIP + Embedding Gemma (optional Narrative upload sub-toggle).
  captionClipGemma,
}

extension VlmPipelineTierX on VlmPipelineTier {
  bool get needsVlm => this != VlmPipelineTier.rawOnly;

  bool get needsImageEmbedding =>
      this != VlmPipelineTier.rawOnly && ImageSceneGateCapability.isSupported;

  bool get needsTextEmbedding =>
      this == VlmPipelineTier.captionClipGemma &&
      ImageSceneGateCapability.isSupported;

  bool isModelRequired(ModelId id) {
    switch (id) {
      case ModelId.vlm:
        return needsVlm && VlmCapability.isPlatformVlmCapable;
      case ModelId.imageEmbedding:
        return needsImageEmbedding;
      case ModelId.textEmbedding:
        return needsTextEmbedding;
      case ModelId.smartTurn:
        return PipelineConfig.smartTurnEnabled &&
            VasCapability.smartTurnNeeded &&
            (kVasVoicePrefetchModelOrder.contains(id) ||
                kVasListeningPrefetchModelOrder.contains(id));
      default:
        return kVasVoicePrefetchModelOrder.contains(id) ||
            kVasListeningPrefetchModelOrder.contains(id);
    }
  }

  String get displayLabel {
    switch (this) {
      case VlmPipelineTier.rawOnly:
        return 'Raw image only';
      case VlmPipelineTier.captionClip:
        return 'Caption + CLIP';
      case VlmPipelineTier.captionClipGemma:
        return 'Caption + CLIP + Gemma';
    }
  }

  static VlmPipelineTier fromStorage(String? raw) {
    return VlmPipelineTier.values.firstWhere(
      (t) => t.name == raw,
      orElse: () => VlmPipelineTier.captionClipGemma,
    );
  }
}

/// Active tier + prefetch order helpers (single source of truth).
abstract final class VisionPipelineConfig {
  VisionPipelineConfig._();

  /// Test override: the saved tier needs device storage.
  @visibleForTesting
  static VlmPipelineTier? debugTier;

  static VlmPipelineTier currentTier() =>
      debugTier ?? UserPrefs().vlmPipelineTier;

  static bool get isRawOnly => currentTier() == VlmPipelineTier.rawOnly;

  static bool get captionEnabled => currentTier().needsVlm;

  static bool get sceneGateEnabled => currentTier().needsImageEmbedding;

  static bool get captionEmbeddingEnabled => currentTier().needsTextEmbedding;

  /// Prefetch / connect download order for the active speech + vision tier.
  ///
  /// [includeVision] false for Phone/glassless — voice only (no VLM/CLIP/Gemma).
  /// Without on-device speech, vision is added only for own-key sessions
  /// ([VlmCapability.runsWithOwnKey]).
  static List<ModelId> prefetchOrder({
    bool? speechOnDevice,
    bool includeVision = true,
  }) {
    final speech = speechOnDevice ?? true;
    final order = List<ModelId>.from(
      speech ? kVasVoicePrefetchModelOrder : kVasListeningPrefetchModelOrder,
    );
    if (!VasCapability.smartTurnNeeded) {
      order.remove(ModelId.smartTurn);
    }

    if (!includeVision || (!speech && !VlmCapability.runsWithOwnKey)) {
      return order;
    }

    final tier = currentTier();
    if (tier.needsVlm && VlmCapability.isPlatformVlmCapable) {
      order.add(ModelId.vlm);
    }
    if (tier.needsImageEmbedding) {
      order.add(ModelId.imageEmbedding);
    }
    if (tier.needsTextEmbedding) {
      order.add(ModelId.textEmbedding);
    }
    return order;
  }

  static bool isPrefetchModelSatisfied(
    ModelId id,
    bool Function(ModelId) isDiskCached, {
    bool Function(ModelId)? isSessionSkipped,
  }) {
    if (isSessionSkipped != null && isSessionSkipped(id)) {
      return true;
    }
    final tier = currentTier();
    if (id == ModelId.vlm && !VlmCapability.isPlatformVlmCapable) {
      return true;
    }
    if ((id == ModelId.imageEmbedding || id == ModelId.textEmbedding) &&
        !ImageSceneGateCapability.isSupported) {
      return true;
    }
    if (!tier.isModelRequired(id)) {
      return true;
    }
    return isDiskCached(id);
  }
}

/// Voice models only (VAD → WW → Whisper → SpeakerId → TTS → Nemotron →
/// GLiNEREL), in load order. Nemotron loads after the TTS model and GLiNEREL
/// after Nemotron (one native start at a time). GLiNEREL is in the set only in
/// builds that carry it ([GlinerelVoiceModel.inBuild]).
List<ModelId> get kVasVoicePrefetchModelOrder => [
  ModelId.vad,
  ModelId.wakeWord,
  ModelId.smartTurn,
  ModelId.whisper,
  ModelId.speakerId,
  ModelId.tts,
  ModelId.nemotronDiarization,
  if (GlinerelVoiceModel.inBuild) ModelId.glinerel,
];
