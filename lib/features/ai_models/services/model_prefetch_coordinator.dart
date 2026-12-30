import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';
import 'package:noa/features/ai_models/services/voice_models_storage_gate.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/storage/auth_session_store.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_checkpoint_revision_provider.dart';
import 'package:noa/features/ai_models/providers/model_prefetch_running_provider.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_load_session_gate.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/services/vision_disk_prefetch_scheduler.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/features/ai_models/services/vas_session_model_coordinator.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';

final _log = Logger('ModelPrefetchCoordinator');

/// VAS model download / resident session load coordination.
///
/// Pre-login: disk prefetch loop ([VasModelLoadMode.prefetch]) auto-started
/// from splash on any network. Apple Background Assets and Play packs are
/// OS-managed downloads under the OS's own cellular rules; the app asks
/// nothing itself (the HF fallback then also downloads on any network).
/// Post-login: resident session load via [VasSessionModelCoordinator].
class ModelPrefetchCoordinator with WidgetsBindingObserver {
  ModelPrefetchCoordinator(this._ref);

  final Ref _ref;

  final ModelPrefetchCheckpoint _checkpoint = ModelPrefetchCheckpoint();
  late final VasSessionModelCoordinator _sessionCoordinator =
      VasSessionModelCoordinator(_ref, _checkpoint);

  bool _foreground = true;
  bool _paused = false;
  bool _pausedForConnectLoad = false;
  bool _prefetchRunning = false;
  Future<void>? _prefetchLoopFuture;
  bool _phoneVisionRunning = false;
  Timer? _phoneVisionRetryTimer;
  bool _observerRegistered = false;
  StreamSubscription<ConnectivityState>? _connectivitySub;

  bool get isRunning =>
      _prefetchRunning || _sessionCoordinator.isLoadInProgress;

  ModelPrefetchCheckpoint get checkpoint => _checkpoint;

  VasSessionModelCoordinator get sessionCoordinator => _sessionCoordinator;

  /// Pauses prefetch while [LiveKitController] runs connect-mode
  /// [VasModelLoadSequence]. Does not block on in-flight downloads — the gate
  /// and [VasModelLoadSequence.shouldAbort] prevent session-model invalidation.
  void pauseForConnectLoad() {
    _pausedForConnectLoad = true;
    _ref.read(modelLoadSessionGateProvider).beginConnectLoad();
    _log.info('[MODEL_PREFETCH] Paused for active VAS connect load');
  }

  void resumeAfterConnectLoad() {
    if (!_pausedForConnectLoad) {
      return;
    }
    _pausedForConnectLoad = false;
    _ref.read(modelLoadSessionGateProvider).endConnectLoad();
    _log.info('[MODEL_PREFETCH] Resumed after VAS connect load');
    startPrefetchIfNeeded();
  }

  void registerLifecycleObserver() {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    if (_observerRegistered) {
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _observerRegistered = true;
    _foreground =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _watchConnectivityForResume();
  }

  /// An interrupted download resumes the moment connectivity returns.
  void _watchConnectivityForResume() {
    _connectivitySub = _ref
        .read(connectivityMonitoringServiceProvider)
        .stateStream
        .listen((state) {
          if (!state.isConnected) {
            return;
          }
          startPrefetchIfNeeded();
        });
  }

  void dispose() {
    if (_observerRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _observerRegistered = false;
    }
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _phoneVisionRetryTimer?.cancel();
    _phoneVisionRetryTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    switch (state) {
      case AppLifecycleState.resumed:
        _foreground = true;
        _paused = false;
        _sessionCoordinator.onAppForegroundChanged(
          foreground: true,
          paused: false,
        );
        _log.info('[MODEL_PREFETCH] App resumed — may continue model load');
        startPrefetchIfNeeded();
        unawaited(_retryStorageFailuresIfRoom());
      case AppLifecycleState.inactive:
        _log.fine('[MODEL_PREFETCH] App inactive — model load continues');
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _foreground = false;
        _paused = true;
        _sessionCoordinator.onAppForegroundChanged(
          foreground: false,
          paused: true,
        );
        _log.info('[MODEL_PREFETCH] App backgrounded — model load paused');
    }
  }

  /// Starts pre-login disk prefetch or post-login resident session load.
  /// Runs on any network.
  void startPrefetchIfNeeded() {
    if (!VasCapability.isPlatformSupported()) {
      return;
    }
    if (!_foreground || _paused) {
      return;
    }

    final loggedIn = AuthSessionStore.isLoggedIn;

    if (loggedIn) {
      if (_checkpoint.isPrefetchCompleteForCurrentRevision &&
          areVasSessionModelsReady(_ref.read(modelRegistryProvider))) {
        _log.fine('[MODEL_PREFETCH] Session models resident — no load');
        // Phone counts skipped vision as complete; its disk may still be empty.
        _kickOffPhoneVisionDownloadIfNeeded();
        return;
      }
      _sessionCoordinator.startSessionLoadIfNeeded();
      _kickOffLoggedInVisionDiskPrefetchIfNeeded();
      // Right after login voice is usually still loading, so the kick above
      // defers. Re-arm once the session load settles; otherwise vision waited
      // for the next trigger, which in practice was Halo connecting.
      if (_sessionCoordinator.isLoadInProgress) {
        unawaited(
          _sessionCoordinator.awaitSessionLoad().then((_) {
            if (_ref.mounted) {
              _kickOffLoggedInVisionDiskPrefetchIfNeeded();
            }
          }),
        );
      }
      return;
    }

    // A device key is registered through our backend, which needs a signed-in
    // user: before login every model would fail and stay failed after it.
    // The logged-in load above starts them once the user signs in.
    if (ModelRegistry.usesDeviceKeys) {
      _log.fine(
        '[MODEL_PREFETCH] Device keys need sign-in — waiting for login',
      );
      return;
    }

    if (_checkpoint.isPrefetchCompleteForCurrentRevision) {
      _log.fine('[MODEL_PREFETCH] Disk prefetch already complete');
      return;
    }

    if (_prefetchRunning) {
      return;
    }

    scheduleMicrotask(_runPrefetchLoop);
  }

  Future<void> _runPrefetchLoop() async {
    if (_prefetchRunning) {
      return _prefetchLoopFuture;
    }
    _prefetchRunning = true;
    _ref.read(modelPrefetchRunningProvider.notifier).setRunning(true);
    final started = DateTime.now();
    _log.info('[MODEL_PREFETCH] Starting pre-login prefetch loop');

    _prefetchLoopFuture = () async {
      try {
        while (_foreground &&
            !_paused &&
            !_pausedForConnectLoad &&
            VasCapability.isPlatformSupported() &&
            !_checkpoint.isPrefetchCompleteForCurrentRevision) {
          if (AuthSessionStore.isLoggedIn) {
            break;
          }

          // No room for the on-device voice models: the background download
          // skips them instead of failing. Every pass: on Android, whether
          // this phone runs voice on-device is only known once the hardware
          // check answers, which can be after the first pass.
          await VoiceModelsStorageGate.refresh();

          final registry = _ref.read(modelRegistryProvider.notifier);
          // Abort the in-flight sequence the moment the user logs in. VLM is the
          // last/largest prefetch step; without this, logging into Phone mid-VLM
          // download would keep the registry busy and make the Phone session wait
          // on a model it never uses. Post-login the session coordinator owns
          // loading (Phone = VAD+WW+STT+TTS, Halo = + VLM warm cache).
          await VasModelLoadSequence.run(
            registry: registry,
            mode: VasModelLoadMode.prefetch,
            checkpoint: _checkpoint,
            logTag: 'MODEL_PREFETCH',
            speechOnDevice: VasCapability.isOnDeviceSpeechSupported(),
            shouldAbort: () =>
                _pausedForConnectLoad ||
                AuthSessionStore.isLoggedIn ||
                _ref
                    .read(modelLoadSessionGateProvider)
                    .shouldAbort(ModelLoadPriority.prefetch),
          );

          if (_ref.mounted) {
            _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
          }

          if (_checkpoint.isPrefetchCompleteForCurrentRevision) {
            break;
          }

          if (AuthSessionStore.isLoggedIn) {
            break;
          }

          if (!_foreground || _paused) {
            break;
          }

          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      } catch (e, st) {
        _log.warning('[MODEL_PREFETCH] Loop error (non-fatal): $e', e, st);
      } finally {
        _prefetchRunning = false;
        if (_ref.mounted) {
          _ref.read(modelPrefetchRunningProvider.notifier).setRunning(false);
          _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
        }
        final elapsed = DateTime.now().difference(started);
        _log.info(
          '[MODEL_PREFETCH] Prefetch loop ended '
          '(complete=${_checkpoint.isPrefetchCompleteForCurrentRevision}, '
          '${elapsed.inSeconds}s)',
        );

        if (_ref.mounted &&
            AuthSessionStore.isLoggedIn &&
            !_checkpoint.isPrefetchCompleteForCurrentRevision) {
          startPrefetchIfNeeded();
        }
      }
    }();

    return _prefetchLoopFuture;
  }

  /// Background VLM + CLIP/Gemma disk prefetch after login when the pre-login
  /// loop was interrupted (e.g. Halo connect mid-download).
  void _kickOffLoggedInVisionDiskPrefetchIfNeeded() {
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    // Phone never loads vision for use; it only fetches it to disk.
    if (_ref.read(glasslessModeNotifierProvider)) {
      _kickOffPhoneVisionDownloadIfNeeded();
      return;
    }
    if (_pausedForConnectLoad) {
      return;
    }
    if (_sessionCoordinator.isLoadInProgress) {
      _log.fine(
        '[MODEL_PREFETCH] Deferring vision disk prefetch — session load active',
      );
      return;
    }
    if (!areVasSessionModelsReady(_ref.read(modelRegistryProvider))) {
      _log.fine(
        '[MODEL_PREFETCH] Deferring vision disk prefetch — voice not ready',
      );
      return;
    }
    if (!VasCapability.isOnDeviceSpeechSupported() &&
        !VlmCapability.runsWithOwnKey) {
      return;
    }
    if (!VlmCapability.isPlatformVlmCapable) {
      return;
    }
    if (_checkpoint.isPrefetchCompleteForCurrentRevision) {
      return;
    }

    final needsVlm =
        VisionPipelineConfig.captionEnabled &&
        !_checkpoint.isPrefetchModelSatisfied(ModelId.vlm);
    final needsEmbeddings =
        VisionPipelineConfig.sceneGateEnabled &&
        (!_checkpoint.isPrefetchModelSatisfied(ModelId.imageEmbedding) ||
            (VisionPipelineConfig.captionEmbeddingEnabled &&
                !_checkpoint.isPrefetchModelSatisfied(ModelId.textEmbedding)));

    if (!needsVlm && !needsEmbeddings) {
      return;
    }

    _log.info(
      '[MODEL_PREFETCH] Logged-in vision disk prefetch '
      '(vlm=$needsVlm, embeddings=$needsEmbeddings)',
    );

    _ref
        .read(visionDiskPrefetchSchedulerProvider)
        .scheduleWhenMemorySafe(
          checkpoint: _checkpoint,
          logTag: 'MODEL_PREFETCH',
        );
  }

  /// Phone mode never loads vision for use, but the models still download so
  /// a later switch to Halo does not wait on them
  /// ([VasModelLoadSequence.downloadVisionThenUnload]). Voice never waits:
  /// runs only once voice is resident and between conversations, and stops
  /// at the next model when a session start (connect load) begins;
  /// [resumeAfterConnectLoad] picks it up again.
  void _kickOffPhoneVisionDownloadIfNeeded() {
    if (_phoneVisionRunning) {
      return;
    }
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    if (!_ref.read(glasslessModeNotifierProvider)) {
      VasModelLoadSequence.forgetOwedPhoneVisionUnloads();
      return;
    }
    // Resumes from the lifecycle observer; a model loaded in the background
    // could not be unloaded there (SDK policy).
    if (!_foreground || _paused) {
      return;
    }
    if (!_sessionCoordinator.isLoadInProgress && !_pausedForConnectLoad) {
      unawaited(
        VasModelLoadSequence.unloadOwedPhoneVision(
          registry: _ref.read(modelRegistryProvider.notifier),
          logTag: 'MODEL_PREFETCH',
        ),
      );
    }
    if (_pausedForConnectLoad || _sessionCoordinator.isLoadInProgress) {
      return;
    }
    if (!VlmCapability.isPlatformVlmCapable) {
      return;
    }
    if (!areVasSessionModelsReady(_ref.read(modelRegistryProvider))) {
      return;
    }
    final missing = VasModelLoadSequence.visionModelsMissingOnDisk(_checkpoint);
    if (missing.isEmpty) {
      return;
    }
    if (_phoneVoiceBusy()) {
      _phoneVisionRetryTimer?.cancel();
      _phoneVisionRetryTimer = Timer(
        const Duration(seconds: 30),
        _kickOffPhoneVisionDownloadIfNeeded,
      );
      return;
    }
    _phoneVisionRunning = true;
    _log.info('[MODEL_PREFETCH] Phone vision download $missing');
    final gate = _ref.read(modelLoadSessionGateProvider);
    unawaited(
      VasModelLoadSequence.downloadVisionThenUnload(
        registry: _ref.read(modelRegistryProvider.notifier),
        checkpoint: _checkpoint,
        logTag: 'MODEL_PREFETCH',
        shouldAbort: () =>
            !_ref.mounted ||
            !_foreground ||
            _paused ||
            _pausedForConnectLoad ||
            !AuthSessionStore.isLoggedIn ||
            !_ref.read(glasslessModeNotifierProvider) ||
            gate.shouldAbort(ModelLoadPriority.prefetch) ||
            _phoneVoiceBusy(),
        keepLoaded: () =>
            _ref.mounted && !_ref.read(glasslessModeNotifierProvider),
        canUnloadNow: () => _foreground && !_paused,
      ).whenComplete(() {
        _phoneVisionRunning = false;
        if (_ref.mounted) {
          _ref.read(modelPrefetchCheckpointRevisionProvider.notifier).bump();
        }
      }),
    );
  }

  bool _phoneVoiceBusy() {
    return VasModelLoadSequence.isConversationOpen?.call() == true ||
        VasModelLoadSequence.isNoteTakingActive?.call() == true ||
        VasModelLoadSequence.isSpeakerEnrollmentActive?.call() == true;
  }

  /// Force-reload session models (Settings error banner).
  Future<void> reloadSessionModels() async {
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    _sessionCoordinator.startSessionLoadIfNeeded(force: true);
    await _sessionCoordinator.awaitSessionLoad();
  }

  /// User Reload — abort native work, clear vision skip, retry failed models.
  ///
  /// Connect UI hides the Settings banner, so this is also the launch-screen
  /// retry path. Must not no-op while connect/session load is active.
  Future<void> retryFailedModelsFromUser() async {
    final phoneMode = _ref.read(glasslessModeNotifierProvider);
    final registry = _ref.read(modelRegistryProvider.notifier);
    final retryingVision =
        !phoneMode && registry.statusOf(ModelId.vlm).hasError;
    if (!phoneMode) {
      _checkpoint.clearVisionSessionSkips();
    }
    if (retryingVision) {
      VasModelLoadSequence.resetVlmNpuWarmTouchForProcess();
    }
    await registry.reloadFailedModels(includeVision: !phoneMode);
    if (!AuthSessionStore.isLoggedIn) {
      return;
    }
    await reloadSessionModels();
    if (phoneMode || !_ref.mounted) {
      return;
    }
    if (_ref.read(modelLoadSessionGateProvider).isConnectLoadActive) {
      return;
    }
    final vlm = registry.statusOf(ModelId.vlm);
    if (!vlm.hasError) {
      return;
    }
    VasModelLoadSequence.kickOffVlmNpuWarmCache(
      registry: registry,
      checkpoint: _checkpoint,
      logTag: 'USER_RELOAD',
      settleDelay: Duration.zero,
      requireTtsReady: true,
    );
  }

  /// Back in the app: the user may have freed space. When a model refused
  /// for space now fits, run the same Reload as the banner button, once (no
  /// tap needed). Cloud vs on-device voice is re-decided at the next session
  /// start, never under a running one. Never throws.
  Future<void> _retryStorageFailuresIfRoom() async {
    try {
      await VoiceModelsStorageGate.refresh();
      final registry = _ref.read(modelRegistryProvider.notifier);
      ModelId? fitsNow;
      for (final id in ModelId.values) {
        final status = registry.statusOf(id);
        final message = status.errorMessage ?? '';
        if (!status.hasError ||
            !message.startsWith(ModelStoragePlanner.messagePrefix)) {
          continue;
        }
        try {
          await ModelDownloadRoom.ensure(id);
        } on ModelStorageException {
          continue;
        }
        fitsNow = id;
        break;
      }
      if (fitsNow == null || !_ref.mounted) {
        return;
      }
      _log.info('[STORAGE] room now for $fitsNow — reloading');
      await retryFailedModelsFromUser();
    } catch (e) {
      _log.warning('[STORAGE] resume re-check failed: $e');
    }
  }

  /// Per-row Retry — same safety as [retryFailedModelsFromUser], one [ModelId].
  Future<void> retryModelFromUser(ModelId id) async {
    final phoneMode = _ref.read(glasslessModeNotifierProvider);
    final registry = _ref.read(modelRegistryProvider.notifier);
    final isVision = ModelPrefetchCheckpoint.kVisionPrefetchModelIds.contains(
      id,
    );
    if (phoneMode && isVision) {
      _log.info('[USER_RELOAD] Skip phone vision retry for $id');
      return;
    }
    if (!phoneMode && isVision) {
      _checkpoint.clearVisionSessionSkips();
    }
    if (!phoneMode && id == ModelId.vlm) {
      VasModelLoadSequence.resetVlmNpuWarmTouchForProcess();
    }

    _log.info('[USER_RELOAD] Retry single model $id');
    await registry.stopAndResetModel(id, allowDuringSessionLoad: true);
    if (Platform.isIOS) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    await registry.ensureReady(id).catchError((_) {});

    if (!AuthSessionStore.isLoggedIn || !_ref.mounted) {
      return;
    }
    if (_ref.read(modelLoadSessionGateProvider).isConnectLoadActive) {
      return;
    }
    await reloadSessionModels();
    if (phoneMode || !_ref.mounted || id != ModelId.vlm) {
      return;
    }
    final vlm = registry.statusOf(ModelId.vlm);
    if (!vlm.hasError) {
      return;
    }
    VasModelLoadSequence.kickOffVlmNpuWarmCache(
      registry: registry,
      checkpoint: _checkpoint,
      logTag: 'USER_RELOAD_ONE',
      settleDelay: Duration.zero,
      requireTtsReady: true,
    );
  }
}
