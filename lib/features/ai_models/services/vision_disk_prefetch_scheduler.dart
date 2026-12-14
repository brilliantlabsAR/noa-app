import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/services/standby_coordinator.dart';

final _log = Logger('VisionDiskPrefetchScheduler');

final visionDiskPrefetchSchedulerProvider =
    Provider<VisionDiskPrefetchScheduler>((ref) {
      final scheduler = VisionDiskPrefetchScheduler(ref);
      ref.onDispose(scheduler.dispose);
      return scheduler;
    });

/// Defers VLM + CLIP/Gemma disk work until memory pressure is lower.
///
/// Both platforms. iOS: loading VLM while VAD/WW/Whisper/TTS are ANE-resident
/// can exceed the ~2GB jetsam limit. Android: the VLM load evicts Whisper from
/// the NPU racing slot. Halo standby pauses LC3 inference — a safer window;
/// Phone mode (no standby) runs on the 120 s fallback.
class VisionDiskPrefetchScheduler {
  VisionDiskPrefetchScheduler(this._ref);

  final Ref _ref;

  Timer? _fallbackTimer;
  ProviderSubscription<StandbyCoordinatorState>? _standbySub;
  bool _armed = false;

  void scheduleWhenMemorySafe({
    required ModelPrefetchCheckpoint checkpoint,
    required String logTag,
    VasModelLoadProgress? progress,
  }) {
    if (!VisionPipelineConfig.captionEnabled) {
      return;
    }
    if (_armed) {
      _log.fine('[$logTag] Vision disk prefetch already deferred');
      return;
    }

    _armed = true;
    _log.info(
      '[$logTag] Vision disk prefetch deferred — waiting for Halo standby '
      '(or 120s fallback)',
    );

    void runNow(String reason) {
      if (!_armed) {
        return;
      }
      _armed = false;
      _fallbackTimer?.cancel();
      _fallbackTimer = null;
      _standbySub?.close();
      _standbySub = null;
      _kickOffNow(
        checkpoint: checkpoint,
        logTag: logTag,
        progress: progress,
        reason: reason,
      );
    }

    _standbySub = _ref.listen<StandbyCoordinatorState>(
      standbyCoordinatorProvider,
      (previous, next) {
        final entered =
            next.phase == StandbyCoordinatorPhase.inStandby &&
            previous?.phase != StandbyCoordinatorPhase.inStandby;
        if (entered) {
          runNow('Halo standby');
        }
      },
    );

    // If already in standby when scheduled, run on next microtask.
    final standby = _ref.read(standbyCoordinatorProvider);
    if (standby.phase == StandbyCoordinatorPhase.inStandby) {
      scheduleMicrotask(() => runNow('already in standby'));
      return;
    }

    _fallbackTimer = Timer(const Duration(seconds: 120), () {
      runNow('120s fallback');
    });
  }

  void _kickOffNow({
    required ModelPrefetchCheckpoint checkpoint,
    required String logTag,
    VasModelLoadProgress? progress,
    required String reason,
  }) {
    _log.info('[$logTag] Vision disk prefetch unblocked ($reason)');
    VasModelLoadSequence.kickOffVlmNpuWarmCache(
      registry: _ref.read(modelRegistryProvider.notifier),
      checkpoint: checkpoint,
      progress: progress,
      logTag: logTag,
      settleDelay: Duration.zero,
      isVoiceBusy: () {
        if (!_ref.mounted) {
          return true;
        }
        final phase = _ref.read(conversationCoordinatorProvider);
        return _ref.read(ttsAudioServiceProvider) ||
            _ref.read(agentSpeakingProvider) ||
            phase == ConversationPhase.agentSpeaking ||
            phase == ConversationPhase.userSpeaking;
      },
      onComplete: () {
        if (_ref.mounted) {
          _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
        }
      },
    );
  }

  void dispose() {
    _armed = false;
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _standbySub?.close();
    _standbySub = null;
  }
}
