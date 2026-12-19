import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:logging/logging.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/features/ai_models/utils/qlip_call_trace.dart';
import 'package:noa/core/utils/glinerel_voice_model.dart';
import 'package:noa/core/utils/on_device_ai_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/ios_apple_assets.dart';
import 'package:noa/features/ai_models/models/ios_hf_revisions.dart';
import 'package:noa/features/ai_models/models/model_config.dart';
import 'package:noa/features/ai_models/models/model_configs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_progress_activity.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';
import 'package:noa/features/ai_models/services/model_update_service.dart';
import 'package:noa/features/ai_models/services/npu_session_log.dart';
import 'package:noa/features/ai_models/models/play_ai_pack_settings.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';
import 'package:noa/features/ai_models/services/ai_pack_confirmation_bridge.dart';
import 'package:noa/features/ai_models/services/model_load_session_gate.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/qlip_lifecycle_adapter.dart';
import 'package:noa/features/ai_models/services/thestage_device_key_auth.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/features/ai_models/utils/model_start_stall.dart';
import 'package:noa/features/ai_models/utils/sdk_progress_tick.dart';
import 'package:noa/features/ai_models/utils/unknown_native_model_error.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/notes/glinerel_v1.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

export 'package:noa/features/ai_models/utils/unknown_native_model_error.dart'
    show
        isUnknownNativeModelError,
        modelIdFromUnknownNativeError,
        scheduleUnknownNativeRecover;

part 'model_registry_notifier.g.dart';
part 'registry/model_registry_state_mixin.dart';
part 'registry/model_registry_whisper_mixin.dart';
part 'registry/model_registry_vlm_mixin.dart';
part 'registry/model_registry_reset_mixin.dart';
part 'registry/model_registry_load_mixin.dart';
part 'registry/model_registry_progress_mixin.dart';
part 'registry/model_registry_start_mixin.dart';

// ─── State ────────────────────────────────────────────────────────────────────

/// Full registry state: one [ModelStatus] per [ModelId].
typedef ModelRegistryState = Map<ModelId, ModelStatus>;

// ─── Notifier ─────────────────────────────────────────────────────────────────

/// Centralized registry that owns downloading, initialising, and tracking every
/// on-device ML model.
///
/// ### Usage
///
/// ```dart
/// // Load a model (waits if already loading, no-op if already ready).
/// await ref.read(modelRegistryProvider.notifier).ensureReady(ModelId.vad);
///
/// // Read status of a specific model reactively.
/// final status = ref.watch(modelStatusProvider(ModelId.tts));
///
/// // Load multiple models in parallel.
/// await ref.read(modelRegistryProvider.notifier).ensureAllReady([
///   ModelId.vad, ModelId.wakeWord,
/// ]);
/// ```
///
/// ### Adding a model
/// Edit `model_configs.dart` only — no changes needed here.
@Riverpod(keepAlive: true)
class ModelRegistry extends _$ModelRegistry
    with
        _ModelRegistryStateMixin,
        _ModelRegistryWhisperMixin,
        _ModelRegistryVlmMixin,
        _ModelRegistryResetMixin,
        _ModelRegistryLoadMixin,
        _ModelRegistryProgressMixin,
        _ModelRegistryStartMixin {
  /// Whether the Whisper encoder CoreML weights are currently loaded.
  bool get isWhisperEncoderLoaded => _isWhisperEncoderLoaded;

  // ── Lifecycle ──────────────────────────────────────────────────────────────

  @override
  ModelRegistryState build() {
    bindUnknownNativeModelRecovery(recoverUnknownNativeModelIfNeeded);
    ref.onDispose(() {
      bindUnknownNativeModelRecovery(null);
      unawaited(_dispose());
    });

    // Initialise every model to idle.
    // Loading is driven by AiModelsLoadingModal (shown at login) which calls
    // ensureReady() sequentially for all models. _preloadEager() is removed to
    // avoid a double-load race with the modal's sequential loader.
    final initial = {for (final id in ModelId.values) id: const ModelStatus()};

    return initial;
  }

  // ── Public API ─────────────────────────────────────────────────────────────

  /// Ensures [id] is loaded and ready for inference.
  ///
  /// - Already [ModelPhase.ready] → returns immediately.
  /// - Currently [ModelPhase.loading] → awaits the in-flight load.
  /// - [ModelPhase.idle] or [ModelPhase.error] → starts loading now.
  @override
  Future<void> ensureReady(ModelId id) async {
    final status = state[id]!;

    if (status.isReady) {
      return;
    }

    if (status.isLoading) {
      // Piggy-back on the existing load future.
      return _completers[id]!.future;
    }

    // idle or error → start fresh.
    return _loadModel(id);
  }

  /// Convenience: ensures all [ids] are ready, loading them in parallel.
  Future<void> ensureAllReady(List<ModelId> ids) =>
      Future.wait(ids.map(ensureReady));

  /// Android Hexagon layout: every model stays resident for the session (no
  /// racing group, no Whisper ↔ TTS / VLM swaps; see [QlipLifecycleAdapter]).
  @override
  bool get usesAndroidResidentLayout => Platform.isAndroid;

  /// Bumped on every successful native start of [id]. A composite wired over
  /// the model (the Nemotron notes pipeline) compares it to rewire after a
  /// restart — its wiring still points at the old native slot.
  @override
  int startGeneration(ModelId id) => _startGenerations[id] ?? 0;

  @override
  Future<T> _withHexagonPrepareLock<T>(Future<T> Function() action) async {
    final previous = _hexagonPrepareTail;
    final gate = Completer<void>();
    _hexagonPrepareTail = gate.future;
    if (previous != null) {
      try {
        await previous;
      } catch (_) {}
    }
    try {
      return await action();
    } finally {
      if (!gate.isCompleted) {
        gate.complete();
      }
    }
  }

  /// Ensures QlipSdk.initialize() is called exactly ONCE per session.
  ///
  /// CRITICAL: The native QlipSdkPlugin.handleInitialize() creates a NEW
  /// ModelManager instance every time, destroying all previously loaded
  /// models. This must be called only once per successful app session.
  ///
  /// iOS and Android release and profile builds use TheStage device keys
  /// (public client id, no token); the first launch registers this install
  /// and our backend confirms it before any model starts. Debug builds use
  /// the debug-only token from `--dart-define` (see [usesDeviceKeys]).
  ///
  /// If token initialization fails, [_sdkInitFailed] is set and a
  /// [StateError] is thrown so callers can surface a single, actionable error
  /// without spamming Crashlytics on every model load. A device-key failure
  /// blocks until its own retry time instead.
  @override
  Future<void> _ensureSdkInitialized() {
    if (_sdkInitialized) {
      return Future<void>.value();
    }
    return _sdkInitInFlight ??= _initializeSdk().whenComplete(() {
      _sdkInitInFlight = null;
    });
  }

  /// iOS and Android release and profile builds authenticate with a device
  /// key, never the token. Registering one goes through our backend, so it
  /// needs a signed-in user. Debug builds keep the token.
  static bool get usesDeviceKeys =>
      (Platform.isIOS || Platform.isAndroid) && !kDebugMode;

  Future<void> _initializeSdk() async {
    if (_sdkInitFailed) {
      throw StateError(
        'QlipSdk initialization previously failed — token or device key not '
        'accepted. Restart the app to try again.',
      );
    }
    final blocked = _deviceKeyBlocked;
    if (blocked != null) {
      final retryAt = blocked.retryAt;
      if (retryAt == null || DateTime.now().isBefore(retryAt)) {
        throw blocked;
      }
      _deviceKeyBlocked = null;
    }
    try {
      if (Platform.isIOS) {
        await _selectIosEngineSource();
      }
      if (usesDeviceKeys) {
        await _deviceKeyAuthClient().initializeWithRegistration();
      } else if (Platform.isIOS) {
        await QlipSdk.initialize(apiToken: NoaEnvConstants.theStageDevApiToken);
      } else {
        await QlipSdk.initialize(apiToken: NoaEnvConstants.theStageApiToken);
      }
      await QlipLifecycleAdapter.configureAfterInitialize();
      NpuSessionLog.start();
      unawaited(_removeRetiredNeuTts());
      if (Platform.isAndroid) {
        await OnDeviceAiCapability.refreshAndroidHardwareProbe();
      }
    } on DeviceKeyAuthException catch (e) {
      _log.warning('Device-key setup failed: $e');
      _deviceKeyBlocked = e;
      rethrow;
    } catch (_) {
      _sdkInitFailed = true;
      rethrow;
    }
    _sdkInitialized = true;
  }

  TheStageDeviceKeyAuth _deviceKeyAuthClient() {
    return _deviceKeyAuth ??= TheStageDeviceKeyAuth(
      initialize: () =>
          QlipSdk.initialize(clientId: NoaEnvConstants.theStageClientId),
      register: () async => QlipSdk.deviceRegistration(
        clientId: NoaEnvConstants.theStageClientId,
        development: await _androidDevelopmentKey(),
      ),
      confirm: (registration) => TheStageDeviceKeyAuth.confirmWithBackend(
        ref.read(apiClientProvider).dio,
        registration,
      ),
    );
  }

  /// A model start found this install's key refused (revoked): register a
  /// new key once per launch. No initialize here — that would replace the
  /// ModelManager and drop the models already running.
  Future<void> _recoverRevokedDeviceKey() {
    final blocked = _deviceKeyBlocked;
    if (blocked != null) {
      final retryAt = blocked.retryAt;
      if (retryAt == null || DateTime.now().isBefore(retryAt)) {
        return Future<void>.error(blocked);
      }
      _deviceKeyBlocked = null;
    }
    return _deviceKeyRecovery ??= _deviceKeyAuthClient()
        .registerAndConfirm()
        .catchError((Object e, StackTrace st) {
          _deviceKeyRecovery = null;
          if (e is DeviceKeyAuthException) {
            _deviceKeyBlocked = e;
          }
          return Future<void>.error(e, st);
        });
  }

  /// Android AI-pack fetches can hang or fail when Play has not delivered the
  /// pack. After a stall, wait, or startModel error, retry Hugging Face once.
  @override
  Future<void> _startModelGuarded(
    ModelId id,
    ModelConfig config, {
    Map<String, dynamic>? startConfigOverride,
  }) async {
    _lastProgressBeat[id] = DateTime.now();
    _aiPackParked.remove(id);
    _baNetworkParked.remove(id);
    Timer? androidNoProgressTimer;
    if (Platform.isAndroid) {
      androidNoProgressTimer = Timer(const Duration(seconds: 2), () {
        final current = state[id];
        if (current == null || !current.isLoading) {
          return;
        }
        if (current.activity != ModelActivity.downloading) {
          return;
        }
        if (current.progress >= 0.01) {
          return;
        }
        _updateStatus(id, current.copyWith(activity: ModelActivity.loading));
        _log.info(
          '[$id] No Android download ticks — showing Loading (native start)',
        );
      });
    }
    var enginesPath = config.enginesPath;
    var startConfig = startConfigOverride ?? config.config;
    final revision = config.revision ?? 'main';
    var usedHfFallback = _hfFallbackUsed.contains(id);
    var deviceKeyRetried = false;
    if (usedHfFallback && enginesPath.startsWith('aipack://')) {
      enginesPath = PlayAiPackSettings.hfRepoFor(id);
      startConfig = _stripAiPackKeys(startConfig);
    }
    // Android: a reported bundle update is taken now, before the slot loads.
    await ModelUpdateService.takeBeforeLoad(
      modelType: config.modelType,
      enginesPath: enginesPath,
      startConfig: startConfig,
    );

    try {
      while (true) {
        final pending = _invokeStartModel(
          config: config,
          enginesPath: enginesPath,
          startConfig: startConfig,
          revision: revision,
        );
        try {
          await _awaitStartWithStallWatch(id: id, pending: pending);
          _aiPackParked.remove(id);
          _baNetworkParked.remove(id);
          return;
        } catch (e) {
          _log.warning('[$id] startModel failed: $e');
          if (e is DeviceNotRegisteredException &&
              usesDeviceKeys &&
              !deviceKeyRetried) {
            deviceKeyRetried = true;
            _abandonInFlightStart(pending);
            await _stopNativeModelBestEffort(config.modelName);
            await _recoverRevokedDeviceKey();
            _lastProgressBeat[id] = DateTime.now();
            _log.info('[$id] Device key registered again — retrying start');
            continue;
          }
          final canFallback = _shouldRetryPlayPackFromHuggingFace(
            id: id,
            error: e,
            usedHfFallback: usedHfFallback,
            enginesPath: enginesPath,
          );
          if (!canFallback) {
            _abandonInFlightStart(pending);
            await _stopNativeModelBestEffort(config.modelName);
            rethrow;
          }
          _abandonInFlightStart(pending);
          await _stopNativeModelBestEffort(config.modelName);
          usedHfFallback = true;
          _hfFallbackUsed.add(id);
          _aiPackParked.remove(id);
          _baNetworkParked.remove(id);
          enginesPath = PlayAiPackSettings.hfRepoFor(id);
          startConfig = _stripAiPackKeys(startConfig);
          _lastProgressBeat[id] = DateTime.now();
          _updateStatus(
            id,
            const ModelStatus(
              phase: ModelPhase.loading,
              activity: ModelActivity.downloading,
            ),
          );
          _log.warning(
            '[$id] Play pack unavailable — retrying Hugging Face $enginesPath',
          );
        }
      }
    } finally {
      androidNoProgressTimer?.cancel();
      _baNetworkParked.remove(id);
    }
  }

  /// do not stop models while backgrounded — only on detached.
  @override
  bool _shouldSkipStopModelForBackground() {
    if (!Platform.isIOS) {
      return false;
    }
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    return lifecycle == AppLifecycleState.paused ||
        lifecycle == AppLifecycleState.inactive ||
        lifecycle == AppLifecycleState.hidden;
  }

  Future<void> _dispose() async {
    await _progressSub?.cancel();
    _progressSub = null;
    for (final id in ModelId.values) {
      try {
        await traceQlipCall(
          'stopModel',
          modelConfigs[id]!.modelName,
          () => QlipSdk.stopModel(modelName: modelConfigs[id]!.modelName),
        );
      } catch (_) {}
    }
  }
}

// ─── Convenience selector provider ───────────────────────────────────────────

/// Watches the [ModelStatus] for a single [ModelId].
///
/// ```dart
/// final status = ref.watch(modelStatusProvider(ModelId.vad));
/// if (status.isReady) { ... }
/// ```
@riverpod
ModelStatus modelStatus(Ref ref, ModelId id) =>
    ref.watch(modelRegistryProvider)[id]!;
