import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/vas_model_display_info.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/features/ai_models/services/vas_model_size_estimator.dart';

/// Slice weights for full on-device VAS (sum = 1.0).
const Map<ModelId, double> kVasModelLoadSliceWeights = {
  ModelId.vad: 0.08,
  ModelId.wakeWord: 0.08,
  ModelId.whisper: 0.18,
  ModelId.speakerId: 0.07,
  ModelId.tts: 0.24,
  ModelId.vlm: 0.16,
  ModelId.imageEmbedding: 0.06,
  ModelId.textEmbedding: 0.06,
  ModelId.nemotronDiarization: 0.06,
  // Dev builds only; [loadSliceWeightsForTier] rescales to 1.0.
  ModelId.glinerel: 0.02,
};

/// Hybrid listening-only weights (sum = 1.0).
const Map<ModelId, double> kVasListeningLoadSliceWeights = {
  ModelId.vad: 0.34,
  ModelId.wakeWord: 0.33,
  ModelId.speakerId: 0.33,
};

Map<ModelId, double> loadSliceWeightsForTier({bool? speechOnDevice}) {
  final order = VisionPipelineConfig.prefetchOrder(
    speechOnDevice: speechOnDevice,
  );
  if (order.isEmpty) {
    return const {};
  }
  var total = 0.0;
  final weights = <ModelId, double>{};
  for (final id in order) {
    final w = kVasModelLoadSliceWeights[id] ?? (1.0 / order.length);
    weights[id] = w;
    total += w;
  }
  if (total <= 0) {
    return weights;
  }
  return {for (final e in weights.entries) e.key: e.value / total};
}

/// Per-model row for download UI.
class ModelPrefetchRowProgress {
  const ModelPrefetchRowProgress({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.progress,
    required this.isDiskCached,
    this.estimatedBytes,
  });

  final ModelId id;
  final String label;
  final String subtitle;
  final double progress;
  final bool isDiskCached;
  final int? estimatedBytes;
}

/// Display-only aggregate download progress for prefetch UI.
class PrefetchProgressDetail {
  const PrefetchProgressDetail({
    this.aggregatePercent = 0,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.rows = const [],
  });

  final int aggregatePercent;
  final int downloadedBytes;
  final int totalBytes;
  final List<ModelPrefetchRowProgress> rows;
}

/// Display-only aggregate download progress for prefetch UI.
abstract final class ModelPrefetchProgress {
  ModelPrefetchProgress._();

  static int aggregatePercent(
    ModelRegistryState registry,
    ModelPrefetchCheckpoint checkpoint,
  ) {
    return buildDetail(
      registry: registry,
      checkpoint: checkpoint,
      sizeState: const VasModelSizeState(),
    ).aggregatePercent;
  }

  static bool isComplete(
    ModelPrefetchCheckpoint checkpoint, {
    ModelRegistryState? registry,
  }) {
    if (registry != null && areVasSessionModelsReady(registry)) {
      return true;
    }
    if (checkpoint.isPrefetchCompleteForCurrentRevision) {
      return true;
    }
    return false;
  }

  /// Weighted 0–1 progress across tier-required models (in-memory load).
  static double aggregateLoadProgress(
    ModelRegistryState registry, {
    bool? speechOnDevice,
  }) {
    final weights = loadSliceWeightsForTier(speechOnDevice: speechOnDevice);
    var weighted = 0.0;
    for (final entry in weights.entries) {
      final id = entry.key;
      final weight = entry.value;
      final status = registry[id];
      if (status == null) {
        continue;
      }
      if (status.isReady) {
        weighted += weight;
      } else if (status.isLoading) {
        final p = status.progress.clamp(0.0, 1.0);
        weighted += weight * (p > 0 ? p : 0.35);
      }
    }
    return weighted.clamp(0.0, 1.0);
  }

  /// Weighted 0–1 progress for voice session models only (VAD → WW → STT → TTS).
  ///
  /// Used for connect-time UI completion — vision tier prefetch may continue
  /// in the background without blocking the voice pipeline.
  static double aggregateVoiceSessionLoadProgress(ModelRegistryState registry) {
    final weights = loadSliceWeightsForTier(speechOnDevice: true);
    var totalWeight = 0.0;
    var weighted = 0.0;
    for (final id in kVasVoicePrefetchModelOrder) {
      final weight = weights[id];
      if (weight == null || weight <= 0) {
        continue;
      }
      totalWeight += weight;
      final status = registry[id];
      if (status == null) {
        continue;
      }
      if (status.isReady) {
        weighted += weight;
      } else if (status.isLoading) {
        final p = status.progress.clamp(0.0, 1.0);
        weighted += weight * (p > 0 ? p : 0.35);
      }
    }
    if (totalWeight <= 0) {
      return 0.0;
    }
    return (weighted / totalWeight).clamp(0.0, 1.0);
  }

  /// Human-readable label for the model currently loading.
  static String loadPhaseLabel(
    ModelRegistryState registry, {
    bool? speechOnDevice,
  }) {
    const labels = {
      ModelId.vad: 'Loading Voice Listener...',
      ModelId.wakeWord: 'Loading Hey Noa...',
      ModelId.whisper: 'Loading Speech-to-Text...',
      ModelId.speakerId: 'Loading Voice Profile...',
      ModelId.tts: 'Loading AI Voice...',
      ModelId.nemotronDiarization: 'Loading Speaker Split...',
      ModelId.glinerel: 'Loading Memory Tags...',
      ModelId.vlm: 'Loading Vision Model...',
      ModelId.imageEmbedding: 'Loading Scene Gate...',
      ModelId.textEmbedding: 'Loading Caption Embedding...',
    };
    final order = VisionPipelineConfig.prefetchOrder(
      speechOnDevice: speechOnDevice,
    );
    for (final id in order) {
      final status = registry[id];
      if (status == null) {
        continue;
      }
      if (!status.isReady) {
        return labels[id] ?? 'Loading AI models...';
      }
    }
    return 'Preparing voice listener…';
  }

  static double effectiveProgress(
    ModelId id,
    ModelRegistryState registry,
    ModelPrefetchCheckpoint checkpoint,
  ) {
    if (checkpoint.isModelDiskCached(id)) {
      return 1.0;
    }
    final status = registry[id];
    if (status == null) {
      return 0.0;
    }
    if (status.isReady) {
      return 1.0;
    }
    if (status.isLoading) {
      return status.progress.clamp(0.0, 1.0);
    }
    return 0.0;
  }

  /// [only] limits the detail to those models, and the percent is then out
  /// of their share alone (the header ring shows voice, then vision).
  static PrefetchProgressDetail buildDetail({
    required ModelRegistryState registry,
    required ModelPrefetchCheckpoint checkpoint,
    required VasModelSizeState sizeState,
    bool? speechOnDevice,
    Set<ModelId>? only,
  }) {
    final speech = speechOnDevice ?? VasCapability.isOnDeviceSpeechSupported();
    final weights = loadSliceWeightsForTier(speechOnDevice: speech);
    final displayInfos = vasModelDisplayInfosForTier(speechOnDevice: speech)
        .where((info) => only == null || only.contains(info.id))
        .toList();

    var weighted = 0.0;
    var downloadedBytes = 0;
    var totalBytes = 0;
    final rows = <ModelPrefetchRowProgress>[];

    for (final info in displayInfos) {
      final id = info.id;
      final weight = weights[id] ?? 0;
      final progress = effectiveProgress(id, registry, checkpoint);

      if (checkpoint.isModelDiskCached(id)) {
        weighted += weight;
      } else {
        final status = registry[id];
        if (status != null) {
          if (status.isReady) {
            weighted += weight;
          } else if (status.isLoading) {
            weighted += weight * status.progress.clamp(0.0, 1.0);
          }
        }
      }

      final modelBytes = sizeState.perModelBytes[id] ?? 0;
      final liveStatus = registry[id];
      final liveTotal = liveStatus?.totalBytes ?? 0;
      final liveGot = liveStatus?.downloadedBytes ?? 0;
      if (liveTotal > 0) {
        totalBytes += liveTotal;
        if (checkpoint.isModelDiskCached(id) ||
            (liveStatus?.isReady ?? false)) {
          downloadedBytes += liveTotal;
        } else {
          downloadedBytes += liveGot.clamp(0, liveTotal);
        }
      } else if (modelBytes > 0) {
        totalBytes += modelBytes;
        downloadedBytes += (modelBytes * progress).round();
      }

      rows.add(
        ModelPrefetchRowProgress(
          id: id,
          label: info.label,
          subtitle: info.subtitle,
          progress: progress,
          isDiskCached: checkpoint.isModelDiskCached(id),
          estimatedBytes: liveTotal > 0
              ? liveTotal
              : (modelBytes > 0 ? modelBytes : null),
        ),
      );
    }

    if (totalBytes > 0 && downloadedBytes > totalBytes) {
      downloadedBytes = totalBytes;
    }

    if (only != null) {
      var share = 0.0;
      for (final info in displayInfos) {
        share += weights[info.id] ?? 0;
      }
      // Nothing to download in this set counts as done.
      weighted = share > 0 ? weighted / share : 1.0;
    }

    return PrefetchProgressDetail(
      aggregatePercent: (weighted * 100).round().clamp(0, 100),
      downloadedBytes: downloadedBytes,
      totalBytes: totalBytes,
      rows: rows,
    );
  }
}
