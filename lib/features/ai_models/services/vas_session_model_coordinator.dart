import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/ai_models/services/voice_models_storage_gate.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_running_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_load_session_gate.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/services/background_session_coordinator.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

final _log = Logger('VasSessionModelCoordinator');

/// Optional hooks wired by [VoiceActivityService] to avoid import cycles.
abstract final class VasSessionLoadHooks {
  static Future<void> Function()? onWakeWordReady;
  static void Function()? onSessionModelsReady;

  /// Halo HUD phase string (e.g. `Loading STT...`). Phone mode skips this.
  static void Function(String haloText)? onHaloPhase;
}

/// Model IDs that must be resident for the current VAS tier.
List<ModelId> vasRequiredSessionModelIds({required bool speechOnDevice}) {
  return _withoutUnneeded(
    speechOnDevice ? kVasPhase2GateModelIds : kVasListeningGateModelIds,
  );
}

List<ModelId> _withoutUnneeded(List<ModelId> ids) {
  if (VasCapability.smartTurnNeeded) {
    return ids;
  }
  return [
    for (final id in ids)
      if (id != ModelId.smartTurn) id,
  ];
}

bool _areModelsReady(ModelRegistryState registry, List<ModelId> ids) {
  for (final id in ids) {
    if (!(registry[id]?.isReady ?? false)) {
      return false;
    }
  }
  return true;
}

/// VAD + wake word resident.
bool areVasListeningModelsReady(ModelRegistryState registry) {
  return _areModelsReady(registry, _withoutUnneeded(kVasListeningOnlyModelIds));
}

/// All models required for the active tier (listening-only or full speech).
bool areVasSessionModelsReady(ModelRegistryState registry) {
  return areVasSessionModelsReadyForTier(
    registry,
    speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
  );
}

/// Explicit tier check — use when speech tier may differ from current capability.
bool areVasSessionModelsReadyForTier(
  ModelRegistryState registry, {
  required bool speechOnDevice,
}) {
  return _areModelsReady(
    registry,
    vasRequiredSessionModelIds(speechOnDevice: speechOnDevice),
  );
}

/// Post-login resident on-device model load sequence.
///
/// Runs in parallel with BLE reconnect after auth. Models stay loaded until
/// app detach — no prefetch invalidate loop before LiveKit connect.
class VasSessionModelCoordinator {
  VasSessionModelCoordinator(this._ref, this._checkpoint);

  final Ref _ref;
  final ModelPrefetchCheckpoint _checkpoint;

  /// Longest the session load waits for the Android hardware probe before
  /// picking the speech tier.
  static const Duration _speechTierProbeWait = Duration(seconds: 8);

  Future<void>? _loadFuture;
  bool _forceReloadQueued = false;
  bool _foreground = true;
  bool _paused = false;

  bool get isLoadInProgress => _loadFuture != null;

  void onAppForegroundChanged({
    required bool foreground,
    required bool paused,
  }) {
    _foreground = foreground;
    _paused = paused;
    if (foreground && !paused) {
      startSessionLoadIfNeeded();
    }
  }

  /// Starts the sequential VAS load when logged in and platform-capable.
  /// Defers if a connect-mode load is active; re-queues via gate callback.
  void startSessionLoadIfNeeded({bool force = false}) {
    if (!_mayStartLoad()) {
      _forceReloadQueued = false;
      return;
    }

    final gate = _ref.read(modelLoadSessionGateProvider);
    if (gate.isConnectLoadActive) {
      _log.info(
        '[VAS_SESSION] Deferred — connect load active; will retry on release',
      );
      gate.onConnectRelease(() => startSessionLoadIfNeeded(force: force));
      return;
    }

    final registry = _ref.read(modelRegistryProvider);
    final speechOnDevice = VasCapability.isOnDeviceSpeechSupported();
    if (!force &&
        areVasSessionModelsReadyForTier(
          registry,
          speechOnDevice: speechOnDevice,
        )) {
      _log.fine('[VAS_SESSION] Session models already resident — skip');
      return;
    }

    if (_loadFuture != null) {
      if (force) {
        _forceReloadQueued = true;
        _log.info('[VAS_SESSION] Force reload queued — in-flight load');
      }
      return;
    }

    scheduleMicrotask(() {
      if (_loadFuture != null) {
        return;
      }
      if (!_mayStartLoad()) {
        _forceReloadQueued = false;
        return;
      }
      _forceReloadQueued = false;
      _loadFuture = _runSessionLoad().whenComplete(() {
        _loadFuture = null;
        if (_forceReloadQueued && _ref.mounted) {
          startSessionLoadIfNeeded(force: true);
        }
      });
    });
  }

  /// Await session model load (voice + vision when Halo / not Phone mode).
  ///
  /// Completes only after the full one-shot sequence finishes so Settings
  /// connect UI does not hide after voice and reappear for vision.
  Future<void> awaitSessionLoad() async {
    while (true) {
      final fut = _loadFuture;
      if (fut != null) {
        await fut;
        continue;
      }
      if (!_forceReloadQueued) {
        break;
      }
      startSessionLoadIfNeeded(force: true);
      await Future<void>.delayed(Duration.zero);
      if (_loadFuture == null) {
        _forceReloadQueued = false;
        break;
      }
    }
  }

  bool _mayStartLoad() {
    if (!VasCapability.isPlatformSupported()) {
      return false;
    }
    if (!AuthSessionStore.isLoggedIn) {
      return false;
    }
    if (!VasCapability.isOnDeviceListeningSupported()) {
      return false;
    }
    if (!_foreground || _paused) {
      // Halo-gated background parity: session-required loads (e.g. the
      // whisper↔TTS swap mid-turn) must keep working while locked during
      // an active Halo session. Bulk prefetch stays foreground-only.
      final parityActive = _ref
          .read(backgroundSessionCoordinatorProvider)
          .haloLinked;
      if (!parityActive) {
        return false;
      }
      _log.info(
        '[VAS_SESSION_LOAD] Backgrounded but Halo linked — '
        'session model load allowed',
      );
    }
    return true;
  }

  /// This load can run before a session is bound, so the saved key is read
  /// here. On a failed read the last known answer stays.
  Future<void> _readOwnKeyForSmartTurn() async {
    try {
      await _ref
          .read(savedRealtimeVoiceKeyKindProvider.future)
          .timeout(const Duration(seconds: 2));
      if (_ref.mounted) {
        VasCapability.setOwnRealtimeKeySaved(byokRealtimeKeySaved(_ref.read));
      }
    } catch (e) {
      _log.info('[VAS_SESSION] Saved key read: $e');
    }
  }

  Future<void> _runSessionLoad() async {
    if (!_ref.mounted) {
      return;
    }

    _ref.read(modelPrefetchRunningProvider.notifier).setRunning(true);
    final gate = _ref.read(modelLoadSessionGateProvider);
    gate.beginSessionLoad();
    final started = DateTime.now();
    _log.info('[VAS_SESSION] Starting resident session model load');

    var abortedByConnect = false;

    try {
      final registry = _ref.read(modelRegistryProvider.notifier);
      final phoneMode = _ref.read(glasslessModeNotifierProvider);

      // Android reports "no on-device speech" until the hardware probe has
      // answered. Deciding the tier before that loads hybrid (no Whisper /
      // TTS) on a speech-capable phone for the whole session.
      if (Platform.isAndroid) {
        try {
          await OnDeviceAiCapability.startupProbe().timeout(
            _speechTierProbeWait,
          );
        } catch (e) {
          _log.info('[VAS_SESSION] Hardware probe not settled — $e');
        }
      }
      await _readOwnKeyForSmartTurn();
      // No room for the on-device voice models: load the cloud-voice set
      // (no Whisper / TTS download that would only fail).
      await VoiceModelsStorageGate.refresh();
      final speechOnDevice = VasCapability.isOnDeviceSpeechSupported();

      if (phoneMode) {
        _checkpoint.markVisionModelsSessionSkipped(
          reason: 'phone/glassless session load',
        );
      } else {
        _checkpoint.clearVisionSessionSkips();
      }

      // Halo: voice first; vision NPU warm kicks off in background so
      // "Getting Voice AI Ready" is not held at 100% on VLM compile.
      final wantVisionWarm =
          !phoneMode && (speechOnDevice || VlmCapability.runsWithOwnKey);
      await VasModelLoadSequence.run(
        registry: registry,
        mode: VasModelLoadMode.session,
        checkpoint: _checkpoint,
        logTag: 'VAS_SESSION',
        includeVlmWarmCache: false,
        skipVlmEncoder: phoneMode,
        speechOnDevice: speechOnDevice,
        progress: phoneMode
            ? null
            : VasModelLoadProgress(
                onPhase: (_, _, halo) {
                  VasSessionLoadHooks.onHaloPhase?.call(halo);
                },
              ),
        shouldAbort: () {
          if (!AuthSessionStore.isLoggedIn) {
            return true;
          }
          final abort = gate.shouldAbort(ModelLoadPriority.session);
          if (abort) {
            abortedByConnect = true;
          }
          return abort;
        },
        onAfterWakeWordReady: () async {
          await VasSessionLoadHooks.onWakeWordReady?.call();
        },
        // Early return leaves TTS pending — re-fire ready hook when it lands
        // so VAS does not stay stuck in `loading`.
        onBackgroundTtsReady: () {
          if (!_ref.mounted) {
            return;
          }
          if (!_ref
              .read(modelRegistryProvider.notifier)
              .statusOf(ModelId.tts)
              .isReady) {
            _log.warning(
              '[VAS_SESSION] Background TTS hook skipped — TTS not Ready',
            );
            return;
          }
          _log.info(
            '[VAS_SESSION] Deferred TTS resident — re-running ready hook',
          );
          _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
          VasSessionLoadHooks.onSessionModelsReady?.call();

          // Safe now: TTS is resident — warm VLM without ANE contention.
          if (wantVisionWarm && VisionPipelineConfig.captionEnabled) {
            VasModelLoadSequence.kickOffVlmNpuWarmCache(
              registry: _ref.read(modelRegistryProvider.notifier),
              checkpoint: _checkpoint,
              logTag: 'VAS_SESSION',
              isVoiceBusy: () {
                if (!_ref.mounted) {
                  return true;
                }
                final phase = _ref.read(conversationCoordinatorProvider);
                return _ref.read(ttsAudioServiceProvider) ||
                    _ref.read(agentSpeakingProvider) ||
                    phase == ConversationPhase.agentSpeaking ||
                    phase == ConversationPhase.userSpeaking ||
                    HaloAudioTxBridge.isSpeechTransmitting;
              },
            );
          }
        },
      );

      if (!_ref.mounted) {
        return;
      }

      if (abortedByConnect) {
        _log.info(
          '[VAS_SESSION] Session load aborted — connect priority; '
          'will re-run after connect releases',
        );
        gate.onConnectRelease(() => startSessionLoadIfNeeded());
        return;
      }

      // Halo→Phone mid-load: re-queue voice-only if voice models incomplete.
      if (wantVisionWarm &&
          _ref.read(glasslessModeNotifierProvider) &&
          !areVasSessionModelsReadyForTier(
            _ref.read(modelRegistryProvider),
            speechOnDevice: speechOnDevice,
          )) {
        _log.info(
          '[VAS_SESSION] Phone switch mid Halo load — voice incomplete; '
          're-queue voice-only session load',
        );
        scheduleMicrotask(() => startSessionLoadIfNeeded(force: true));
        return;
      }

      if (_ref.mounted) {
        if (speechOnDevice && registry.statusOf(ModelId.tts).isReady) {
          final vlmCached = _checkpoint.isModelDiskCached(ModelId.vlm);
          await _checkpoint.markAllVasModelsDiskCached(
            includeVlm: wantVisionWarm && vlmCached,
          );
        } else if (!speechOnDevice &&
            areVasListeningModelsReady(_ref.read(modelRegistryProvider))) {
          await _checkpoint.markListeningModelsDiskCached();
        }

        _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
        VasSessionLoadHooks.onSessionModelsReady?.call();

        // Only warm vision after TTS is Ready. Early session return with
        // ttsPending must not start VLM (iOS ANE race → CoreML functionName).
        // Re-check phone mode — soft Halo→Phone mid-load must not schedule VLM.
        final stillWantVisionWarm =
            wantVisionWarm && !_ref.read(glasslessModeNotifierProvider);
        // Own key: no on-device voice model in this session to wait for.
        final ttsReady =
            !speechOnDevice || registry.statusOf(ModelId.tts).isReady;
        if (stillWantVisionWarm &&
            VisionPipelineConfig.captionEnabled &&
            ttsReady) {
          VasModelLoadSequence.kickOffVlmNpuWarmCache(
            registry: registry,
            checkpoint: _checkpoint,
            logTag: 'VAS_SESSION',
            isVoiceBusy: () {
              if (!_ref.mounted) {
                return true;
              }
              if (_ref.read(glasslessModeNotifierProvider)) {
                return true;
              }
              final phase = _ref.read(conversationCoordinatorProvider);
              return _ref.read(ttsAudioServiceProvider) ||
                  _ref.read(agentSpeakingProvider) ||
                  phase == ConversationPhase.agentSpeaking ||
                  phase == ConversationPhase.userSpeaking ||
                  HaloAudioTxBridge.isSpeechTransmitting;
            },
          );
        } else if (wantVisionWarm && _ref.read(glasslessModeNotifierProvider)) {
          _log.info(
            '[VAS_SESSION] Vision warm skipped — phone mode after session load',
          );
        } else if (stillWantVisionWarm && !ttsReady) {
          _log.info('[VAS_SESSION] Vision warm deferred until TTS Ready');
        }
      }

      final elapsed = DateTime.now().difference(started);
      final ttsPending =
          speechOnDevice &&
          !_ref
              .read(modelRegistryProvider.notifier)
              .statusOf(ModelId.tts)
              .isReady;
      final visionWarmEffective =
          wantVisionWarm && !_ref.read(glasslessModeNotifierProvider);
      _log.info(
        '[VAS_SESSION] Session load finished '
        '(ready=${areVasSessionModelsReadyForTier(_ref.read(modelRegistryProvider), speechOnDevice: speechOnDevice)}, '
        'speechOnDevice=$speechOnDevice, wantVisionWarm=$visionWarmEffective, '
        'ttsPending=$ttsPending, ${elapsed.inSeconds}s)',
      );
    } catch (e, st) {
      _log.warning('[VAS_SESSION] Session load error (non-fatal): $e', e, st);
    } finally {
      gate.endSessionLoad();
      if (_ref.mounted) {
        _ref.read(modelPrefetchRunningProvider.notifier).setRunning(false);
        _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
      }
    }
  }
}
