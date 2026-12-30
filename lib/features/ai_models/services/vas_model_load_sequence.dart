import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/glinerel_voice_model.dart';
import 'package:noa/core/utils/image_scene_gate_capability.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/vas_model_display_info.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/model_prefetch_checkpoint.dart';
import 'package:noa/features/ai_models/utils/qlip_call_trace.dart';

final _log = Logger('VasModelLoadSequence');

/// Dedupes concurrent VLM load+invalidate across connect + session coordinators.
Future<void>? _vlmNpuWarmCacheFuture;

/// Retries [kickOffVlmNpuWarmCache] until voice is quiet (TTS/STT not on ANE).
Timer? _vlmNpuWarmRetryTimer;

/// Stage vlm_voice_assistant boots VLM once (`_vlmStarted`) then parks components.
/// We mirror that: at most one NPU compile-cache touch per process when disk-warm.
bool _vlmNpuWarmedThisProcess = false;

/// Halo mic/BLE settle after voice Ready before VLM startModel.
const _vlmWarmSettleDelay = Duration(seconds: 6);
const _vlmWarmBusyRetry = Duration(seconds: 3);

/// Whether this run is silent disk prefetch, post-login resident load, or connect UI.
enum VasModelLoadMode {
  /// Downloads to disk then invalidates (no UI). Resumes from [checkpoint].
  prefetch,

  session,

  /// Full activation for LiveKit/VAS (UI callbacks required at call site).
  connect,
}

/// Optional progress hooks for the Bluetooth AI loading modal (connect only).
class VasModelLoadProgress {
  const VasModelLoadProgress({this.onPhase, this.onActiveModel});

  final void Function(double baseProgress, String phaseText, String haloText)?
  onPhase;

  /// Called when a model slice begins ([baseProgress], [sliceSize], [model]).
  final void Function(ModelId model, double baseProgress, double sliceSize)?
  onActiveModel;
}

/// Which slices of the VAS load sequence to run.
enum VasModelLoadScope { full, vlmOnly }

/// Whether OOM post-step unload should run after [id] finishes loading.
///
/// Per-model: only unload when *this* model was not disk-cached at pass start.
/// TTS stays resident after a cold compile on session and connect alike:
/// a warm launch keeps it anyway, and dropping it left voice features (Story
/// readout) without TTS until something reloaded it. Prefetch never uses
/// this path.
bool shouldPostStepUnloadLargeModel({
  required ModelId id,
  required bool wasDiskCachedAtPassStart,
  required VasModelLoadMode mode,
}) {
  if (mode != VasModelLoadMode.session && mode != VasModelLoadMode.connect) {
    return false;
  }
  if (!kVasFirstRunUnloadAfterCompileIds.contains(id)) {
    return false;
  }
  if (wasDiskCachedAtPassStart) {
    return false;
  }
  // Just paid for TTS startModel + warm-up — keep it. Whisper unload
  // before TTS is enough for peak RAM.
  if (id == ModelId.tts) {
    return false;
  }
  return true;
}

/// Runs VAD → WW → Whisper → TTS → VLM in SDK order.
///
/// Prefetch: skips models already in [checkpoint], then `ensureReady` +
/// `stopAndResetModel` (disk cache kept). Session/connect: skip steps already
/// [ModelPhase.ready] so resident models are not reloaded.
///
/// Session/connect: after each large model loads ([kVasFirstRunUnloadAfterCompileIds]),
/// unload it before the next large step **only when that model itself** was not
/// disk-cached at pass start. A cold TTS must not unload a warm Whisper (Stage
/// keeps STT resident). End-of-pass reload is a no-op when already ready.
class VasModelLoadSequence {
  const VasModelLoadSequence._();

  /// Wired by [VoiceActivityService]: a memory note is open. Optional model
  /// starts (vision warm, disk prefetch) wait — a second compile alongside
  /// the note's own Nemotron load froze Dart for 15 s and dropped LiveKit.
  static bool Function()? isNoteTakingActive;

  /// Wired by [VoiceActivityService]: the speaker-enrollment UI is recording.
  /// A VLM start under it froze takes and cost enrollment retries.
  static bool Function()? isSpeakerEnrollmentActive;

  /// Wired by [VoiceActivityService]: a conversation is open — from wake
  /// through the reply and its follow-up window, not only while someone is
  /// speaking. The vision warm waits: a compile it starts cannot be stopped
  /// when the next turn begins.
  static bool Function()? isConversationOpen;

  /// Resident background starts in flight (see [_startResidentInBackground]).
  static final Map<ModelId, Future<void>> _residentBackgroundStarts = {};

  /// True while a session / connect pass is still bringing a resident model
  /// up in the background (today: the notes model after TTS). Optional
  /// starts — the vision warm, the scene-gate warm-on-capture — wait for it,
  /// so the SDK compiles one model at a time.
  static bool get isResidentBackgroundStartActive =>
      _residentBackgroundStarts.isNotEmpty;

  /// [id] is queued or starting in the background — including the wait for
  /// TTS / other native starts, before its registry row says loading.
  static bool isResidentBackgroundStartPending(ModelId id) =>
      _residentBackgroundStarts.containsKey(id);

  /// Longest a resident background start waits for other native starts.
  static const Duration _residentStartQuietWait = Duration(minutes: 3);

  /// Bring [id] up resident, the same way TTS finishes after the session
  /// load returned — after [after] (the TTS future) and after any other
  /// native start, one at a time, because the SDK compiles on one thread and
  /// two starts at once freeze Dart long enough to drop LiveKit. The Home
  /// session load leaves the returned future to run in the background; a
  /// connect pass awaits it. One start per model per process at a time (a
  /// second caller gets the same future); it never throws, and the disk
  /// checkpoint is set only once the model is Ready.
  static Future<void> _startResidentInBackground({
    required ModelId id,
    required ModelRegistry registry,
    required ModelPrefetchCheckpoint? checkpoint,
    required Future<void>? after,
    required String logTag,
  }) {
    if (registry.statusOf(id).isReady) {
      return Future<void>.value();
    }
    final pending = _residentBackgroundStarts[id];
    if (pending != null) {
      _log.fine('[$logTag] $id background start already pending');
      return pending;
    }
    final onDisk = checkpoint?.isModelDiskCached(id) ?? false;
    _log.info(
      '[$logTag] $id ${onDisk ? 'on disk' : 'not on disk'} — '
      'starting resident in background',
    );
    final done = Completer<void>();
    _residentBackgroundStarts[id] = done.future;
    unawaited(() async {
      try {
        if (after != null) {
          await after.catchError((Object _) {});
        }
        final wait = Stopwatch()..start();
        while ((qlipStartModelInFlight > 0 ||
                registry.statusOf(ModelId.tts).isLoading) &&
            wait.elapsed < _residentStartQuietWait) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        if (!registry.statusOf(id).isReady) {
          await registry.ensureReady(id);
        }
        if (!registry.statusOf(id).isReady) {
          _log.warning('[$logTag] $id background start returned without Ready');
          return;
        }
        _log.info(
          '[$logTag] $id resident (background, waited '
          '${wait.elapsed.inSeconds}s for other starts)',
        );
        if (checkpoint != null && !onDisk) {
          await checkpoint.markModelDiskCached(id);
        }
      } catch (e) {
        _log.warning('[$logTag] $id background start failed: $e');
      } finally {
        _residentBackgroundStarts.remove(id);
        done.complete();
      }
    }());
    return done.future;
  }

  /// Retries the memory-tags model (GLiNEREL, [GlinerelVoiceModel.inBuild])
  /// after it was lost or failed, resident in the background like the notes
  /// model. Never throws.
  static Future<void> retryGlinerelInBackground({
    required ModelRegistry registry,
    required String logTag,
  }) {
    if (!GlinerelVoiceModel.inBuild) {
      return Future<void>.value();
    }
    return _startResidentInBackground(
      id: ModelId.glinerel,
      registry: registry,
      checkpoint: ModelPrefetchCheckpoint(),
      after: null,
      logTag: logTag,
    );
  }

  /// Retries the notes model after a failed load, resident in the background
  /// the same way the session load starts it (one native start at a time;
  /// a second caller gets the pending future). Never throws.
  static Future<void> retryNotesModelInBackground({
    required ModelRegistry registry,
    required String logTag,
  }) {
    return _startResidentInBackground(
      id: ModelId.nemotronDiarization,
      registry: registry,
      checkpoint: null,
      after: null,
      logTag: logTag,
    );
  }

  /// Android: put Whisper back on the NPU after the voice model started
  /// (no-op until both are Ready). Never throws.
  static Future<void> _prepareAndroidListeningLayout(
    ModelRegistry registry,
    String logTag,
  ) async {
    try {
      await registry.ensureVoiceModelsResident();
      _log.info('[$logTag] Android listening NPU layout ready');
    } catch (e, st) {
      _log.warning(
        '[$logTag] ensureVoiceModelsResident failed (non-fatal): $e',
        e,
        st,
      );
    }
  }

  /// VLM NPU warm-cache — [ensureReady] then [parkVlmEngines] (tokenizer warm).
  ///
  /// Parks heavy engines so voice models are not contending. Runs in
  /// background after voice is ready; disk cache only skips HF download.
  static Future<void> runVlmWarmCacheOnly({
    required ModelRegistry registry,
    VasModelLoadProgress? progress,
    required String logTag,
    ModelPrefetchCheckpoint? checkpoint,
  }) {
    return run(
      registry: registry,
      mode: VasModelLoadMode.connect,
      checkpoint: checkpoint,
      logTag: logTag,
      progress: progress,
      scope: VasModelLoadScope.vlmOnly,
    );
  }

  /// Vision models the current tier needs that are not on disk yet. Ignores
  /// the Phone session skip, which otherwise reports them as satisfied.
  static List<ModelId> visionModelsMissingOnDisk(
    ModelPrefetchCheckpoint checkpoint,
  ) {
    return [ModelId.vlm, ModelId.imageEmbedding, ModelId.textEmbedding].where((
      id,
    ) {
      return !VisionPipelineConfig.isPrefetchModelSatisfied(
        id,
        checkpoint.isModelDiskCached,
      );
    }).toList();
  }

  /// Phone mode: get the vision models onto disk without keeping any of them
  /// in memory. The SDK has no download-only call, so each model is started
  /// once and fully unloaded straight after, also when [shouldAbort] fires or
  /// the start fails. Stops between models when [shouldAbort] returns true.
  ///
  /// [keepLoaded] true (the user switched to Halo meanwhile) leaves the model
  /// for Halo's own warm path. [canUnloadNow] false (app in the background,
  /// where the SDK keeps models alive) records the unload as owed;
  /// [unloadOwedPhoneVision] does it on the next foreground kick.
  static Future<void> downloadVisionThenUnload({
    required ModelRegistry registry,
    required ModelPrefetchCheckpoint checkpoint,
    required String logTag,
    required bool Function() shouldAbort,
    required bool Function() keepLoaded,
    required bool Function() canUnloadNow,
  }) async {
    for (final id in visionModelsMissingOnDisk(checkpoint)) {
      if (shouldAbort()) {
        _log.info('[$logTag] Phone vision download paused before $id');
        return;
      }
      _log.info('[$logTag] Phone vision download $id (unload after)');
      try {
        await registry.ensureReady(id);
        await checkpoint.markModelDiskCached(id);
        _log.info('[$logTag] Phone vision $id on disk');
      } catch (e, st) {
        _log.warning(
          '[$logTag] Phone vision download $id failed (non-fatal): $e',
          e,
          st,
        );
      } finally {
        if (keepLoaded()) {
          _log.info('[$logTag] Phone vision $id kept loaded — now Halo mode');
        } else if (!canUnloadNow()) {
          _phoneVisionUnloadOwed.add(id);
          _log.info(
            '[$logTag] Phone vision $id unload owed — app backgrounded',
          );
        } else {
          await registry.stopAndResetModel(id, allowDuringSessionLoad: true);
        }
      }
    }
  }

  /// Vision models a Phone download left loaded because the app was in the
  /// background when they finished.
  static final Set<ModelId> _phoneVisionUnloadOwed = <ModelId>{};

  /// Unloads what [downloadVisionThenUnload] could not while backgrounded.
  /// Call only in the foreground and in Phone mode.
  static Future<void> unloadOwedPhoneVision({
    required ModelRegistry registry,
    required String logTag,
  }) async {
    if (_phoneVisionUnloadOwed.isEmpty) {
      return;
    }
    final owed = _phoneVisionUnloadOwed.toList();
    _phoneVisionUnloadOwed.clear();
    for (final id in owed) {
      _log.info('[$logTag] Phone vision $id owed unload');
      await registry.stopAndResetModel(id, allowDuringSessionLoad: true);
    }
  }

  /// Halo mode wants the vision models loaded: nothing is owed any more.
  static void forgetOwedPhoneVisionUnloads() {
    _phoneVisionUnloadOwed.clear();
  }

  /// True while warm is scheduled (settle/retry) or actively loading.
  /// Photo/caption must wait — settle delay previously left this false.
  static bool get isVlmNpuWarmPending =>
      _vlmNpuWarmRetryTimer?.isActive == true || _vlmNpuWarmCacheFuture != null;

  /// Cancels a scheduled VLM warm (settle/retry). In-flight load is left to
  /// finish; phone mode marks vision session-skipped so [startNow] no-ops.
  static void cancelPendingVlmNpuWarm({required String reason}) {
    final hadTimer = _vlmNpuWarmRetryTimer?.isActive == true;
    _vlmNpuWarmRetryTimer?.cancel();
    _vlmNpuWarmRetryTimer = null;
    if (hadTimer) {
      _log.info('[VAS_SESSION] Vision warm cancelled — $reason');
    }
  }

  /// Cleared on [ModelRegistry.shutdownAllModels] (detached).
  static void resetVlmNpuWarmTouchForProcess() {
    _vlmNpuWarmedThisProcess = false;
  }

  static void _markVlmNpuWarmedThisProcess() {
    _vlmNpuWarmedThisProcess = true;
  }

  /// Fire-and-forget VLM NPU warm-cache (load + park).
  ///
  /// Must not run while TTS [startModel] is in flight — concurrent CoreML
  /// compiles on iOS race ANE and can fail with
  /// `MLModelConfiguration.functionName must be nil…`.
  ///
  /// Also settles Halo mic/BLE and waits until [isVoiceBusy] is false so VLM
  /// compile does not glitch LC3 playback on first speak.
  static void kickOffVlmNpuWarmCache({
    required ModelRegistry registry,
    required String logTag,
    ModelPrefetchCheckpoint? checkpoint,
    VasModelLoadProgress? progress,
    void Function()? onComplete,
    bool requireTtsReady = true,
    bool Function()? isVoiceBusy,
    Duration settleDelay = _vlmWarmSettleDelay,
  }) {
    if (!VisionPipelineConfig.captionEnabled) {
      _log.fine('[$logTag] Vision disk prefetch skipped — raw-only tier');
      return;
    }
    if (_vlmNpuWarmCacheFuture != null) {
      _log.fine('[$logTag] VLM NPU warm-cache already in flight — skip');
      return;
    }

    // Connect VAS_LOAD may already own VLM ensureReady — never start a second
    // warm path (dual ANE load → choppy Halo TX under phone pressure).
    final vlmAlready = registry.statusOf(ModelId.vlm);
    if (vlmAlready.isReady || vlmAlready.isLoading) {
      if (vlmAlready.isReady) {
        _markVlmNpuWarmedThisProcess();
      }
      _log.info(
        '[$logTag] Vision warm skip — VLM already ${vlmAlready.phase.name} '
        '(connect or prior owner)',
      );
      onComplete?.call();
      return;
    }

    // Never race VLM compile against TTS startModel / warm-up. An own-key
    // session never loads TTS, so only a start still in flight holds it back.
    if (requireTtsReady) {
      final tts = registry.statusOf(ModelId.tts);
      if (tts.isLoading || (!tts.isReady && !VlmCapability.runsWithOwnKey)) {
        _log.info(
          '[$logTag] Vision warm deferred — TTS not Ready '
          '(phase=${tts.phase.name})',
        );
        return;
      }
    }

    final diskCached = checkpoint?.isModelDiskCached(ModelId.vlm) ?? false;
    // Disk-warm + still Ready this process → skip. Park-fail invalidate
    // leaves idle + the warmed flag; skipping then stucks connect on
    // Caption Embedding (VLM never Ready, Gemma is the last checklist row).
    if (_vlmNpuWarmedThisProcess &&
        diskCached &&
        registry.statusOf(ModelId.vlm).isReady) {
      _log.info(
        '[$logTag] Vision disk prefetch skip — VLM NPU already touched '
        'this process (disk cached, Ready)',
      );
      onComplete?.call();
      return;
    }

    void startNow() {
      if (_vlmNpuWarmCacheFuture != null) {
        return;
      }
      // Phone soft-switch can flip glassless after warm was scheduled from a
      // prior Halo session load — never start VLM while vision is skipped.
      if (checkpoint?.isVisionSessionSkipped(ModelId.vlm) == true) {
        _log.info(
          '[$logTag] Vision warm aborted at start — vision session-skipped',
        );
        onComplete?.call();
        return;
      }
      final vlmNow = registry.statusOf(ModelId.vlm);
      if (vlmNow.isReady || vlmNow.isLoading) {
        if (vlmNow.isReady) {
          _markVlmNpuWarmedThisProcess();
        }
        _log.info(
          '[$logTag] Vision warm aborted at start — VLM already '
          '${vlmNow.phase.name}',
        );
        onComplete?.call();
        return;
      }
      if (requireTtsReady) {
        final tts = registry.statusOf(ModelId.tts);
        if (tts.isLoading || (!tts.isReady && !VlmCapability.runsWithOwnKey)) {
          _log.info(
            '[$logTag] Vision warm aborted at start — TTS not Ready '
            '(phase=${tts.phase.name})',
          );
          return;
        }
      }
      if (isVoiceBusy?.call() == true) {
        _log.info(
          '[$logTag] Vision warm deferred — voice busy (retry '
          '${_vlmWarmBusyRetry.inSeconds}s)',
        );
        _vlmNpuWarmRetryTimer?.cancel();
        _vlmNpuWarmRetryTimer = Timer(_vlmWarmBusyRetry, startNow);
        return;
      }
      if (VasModelLoadSequence.isNoteTakingActive?.call() == true) {
        _log.info(
          '[$logTag] Vision warm deferred — note open (retry '
          '${_vlmWarmBusyRetry.inSeconds}s)',
        );
        _vlmNpuWarmRetryTimer?.cancel();
        _vlmNpuWarmRetryTimer = Timer(_vlmWarmBusyRetry, startNow);
        return;
      }
      if (VasModelLoadSequence.isSpeakerEnrollmentActive?.call() == true) {
        _log.info(
          '[$logTag] Vision warm deferred — speaker enrollment (retry '
          '${_vlmWarmBusyRetry.inSeconds}s)',
        );
        _vlmNpuWarmRetryTimer?.cancel();
        _vlmNpuWarmRetryTimer = Timer(_vlmWarmBusyRetry, startNow);
        return;
      }
      if (VasModelLoadSequence.isConversationOpen?.call() == true) {
        _log.info(
          '[$logTag] Vision warm deferred — conversation open (retry '
          '${_vlmWarmBusyRetry.inSeconds}s)',
        );
        _vlmNpuWarmRetryTimer?.cancel();
        _vlmNpuWarmRetryTimer = Timer(_vlmWarmBusyRetry, startNow);
        return;
      }
      if (VasModelLoadSequence.isResidentBackgroundStartActive) {
        _log.info(
          '[$logTag] Vision warm deferred — resident model start first '
          '(retry ${_vlmWarmBusyRetry.inSeconds}s)',
        );
        _vlmNpuWarmRetryTimer?.cancel();
        _vlmNpuWarmRetryTimer = Timer(_vlmWarmBusyRetry, startNow);
        return;
      }

      final visionEmbeddings = ImageSceneGateCapability.isSupported;
      _log.info(
        diskCached
            ? '[$logTag] Vision disk prefetch starting (VLM NPU touch'
                  '${visionEmbeddings ? ' + CLIP/Gemma if needed' : ''})'
            : '[$logTag] Vision disk prefetch starting (VLM download + NPU touch'
                  '${visionEmbeddings ? ' + CLIP/Gemma' : ''})',
      );

      _vlmNpuWarmCacheFuture =
          runVlmWarmCacheOnly(
                registry: registry,
                logTag: logTag,
                progress: progress,
                checkpoint: checkpoint,
              )
              .then((_) async {
                _markVlmNpuWarmedThisProcess();
                onComplete?.call();
                _log.info(
                  '[$logTag] Vision disk prefetch done'
                  '${visionEmbeddings ? ' (VLM + embeddings)' : ' (VLM)'}',
                );
              })
              .catchError((Object e, StackTrace st) {
                _log.warning(
                  '[$logTag] Vision disk prefetch failed (non-fatal): $e',
                  e,
                  st,
                );
              })
              .whenComplete(() {
                _vlmNpuWarmCacheFuture = null;
              });

      unawaited(_vlmNpuWarmCacheFuture!);
    }

    _vlmNpuWarmRetryTimer?.cancel();
    if (settleDelay <= Duration.zero) {
      startNow();
      return;
    }
    _log.info(
      '[$logTag] Vision warm scheduled in ${settleDelay.inSeconds}s '
      '(Halo audio settle)',
    );
    _vlmNpuWarmRetryTimer = Timer(settleDelay, startNow);
  }

  static Future<void> run({
    required ModelRegistry registry,
    required VasModelLoadMode mode,
    ModelPrefetchCheckpoint? checkpoint,
    VasModelLoadProgress? progress,
    required String logTag,
    VasModelLoadScope scope = VasModelLoadScope.full,

    /// When true, prefetch stops before the next step (and never invalidates
    /// the current step) so connect-mode load can own session models.
    bool Function()? shouldAbort,

    /// Called after VAD + wake word are ready (session progressive listen).
    Future<void> Function()? onAfterWakeWordReady,

    /// Connect-only: runs after TTS is Ready (includes warm-up inference).
    /// Enrollment must not start earlier — otherwise capture waits on TTS after
    /// the user finishes the phrase.
    Future<void> Function()? onWhileTtsLoading,

    /// Session-only: fires when a deferred background TTS load completes
    /// AFTER this run already returned (STT chain resident, TTS pending).
    /// The caller must re-run its models-ready hook here — nothing else
    /// re-checks readiness once the session load has returned early.
    void Function()? onBackgroundTtsReady,

    /// When true, runs VLM warm-cache (load + invalidate) after TTS in full scope.
    /// Used post-login for Halo — not for Phone mode.
    bool includeVlmWarmCache = false,

    /// When true, skips the VLM encoder step entirely (Phone mode connect).
    bool skipVlmEncoder = false,

    /// When false (hybrid Android), load only VAD + wake word.
    bool speechOnDevice = true,
  }) async {
    final cp = checkpoint;
    if (mode == VasModelLoadMode.prefetch && cp != null) {
      await cp.ensureRevisionStamp();
      final resume = cp.firstModelNeedingPrefetch();
      if (resume == null) {
        _log.info('[$logTag] Prefetch already complete for current revision');
        return;
      }
      _log.info('[$logTag] Prefetch resume from $resume');
    }

    Future<void> prefetchInvalidateIfAllowed(ModelId id) async {
      if (mode != VasModelLoadMode.prefetch) {
        return;
      }
      if (shouldAbort?.call() == true) {
        _log.info(
          '[$logTag] Skipping prefetch invalidate for $id (connect load)',
        );
        return;
      }
      await registry.stopAndResetModel(id);
    }

    // Disk-cache stamps at pass start — per-model warm skips that model's unload.
    final whisperWasCached = cp?.isModelDiskCached(ModelId.whisper) ?? false;
    final ttsWasCached = cp?.isModelDiskCached(ModelId.tts) ?? false;

    bool wasLargeModelDiskCachedAtPassStart(ModelId id) {
      switch (id) {
        case ModelId.whisper:
          return whisperWasCached;
        case ModelId.tts:
          return ttsWasCached;
        default:
          return false;
      }
    }

    /// Unload large models after each session/connect step (OOM-safe).
    /// Only when *this* model was cold at pass start — never tear down warm
    /// Whisper just because TTS still needs compile.
    Future<void> unloadAfterLargeStepIfNeeded({required ModelId id}) async {
      if (!shouldPostStepUnloadLargeModel(
        id: id,
        wasDiskCachedAtPassStart: wasLargeModelDiskCachedAtPassStart(id),
        mode: mode,
      )) {
        if (mode == VasModelLoadMode.session ||
            mode == VasModelLoadMode.connect) {
          if (kVasFirstRunUnloadAfterCompileIds.contains(id) &&
              wasLargeModelDiskCachedAtPassStart(id)) {
            _log.info('[$logTag] Skip post-step unload $id — warm disk cache');
          } else if (id == ModelId.tts) {
            _log.info(
              '[$logTag] Keep TTS resident after cold compile (skip unload)',
            );
          }
        }
        return;
      }
      _log.info(
        '[$logTag] Post-step unload $id (OOM-safe cold compile; disk kept)',
      );
      await registry.stopAndResetModel(id, allowDuringSessionLoad: true);
    }

    bool isSessionOrConnectReady(ModelId id) {
      if (mode != VasModelLoadMode.session &&
          mode != VasModelLoadMode.connect) {
        return false;
      }
      if (id == ModelId.vlm) {
        return false;
      }
      return registry.statusOf(id).isReady;
    }

    Future<void> runStep({
      required ModelId id,
      required double base,
      required double slice,
      required String phase,
      required String halo,
      required Future<void> Function() load,
      bool runInVlmOnlyScope = false,
    }) async {
      if (scope == VasModelLoadScope.vlmOnly && !runInVlmOnlyScope) {
        return;
      }
      // Prefetch must download every required model to disk — on iOS 17 VLM is
      // marked N/A via [ModelPrefetchCheckpoint.isPrefetchModelSatisfied].
      if (mode != VasModelLoadMode.prefetch &&
          scope == VasModelLoadScope.full &&
          runInVlmOnlyScope) {
        if (!includeVlmWarmCache) {
          return;
        }
      }

      // Live check: Phone mid-session must skip vision even if run started Halo.
      final visionId =
          id == ModelId.vlm ||
          id == ModelId.imageEmbedding ||
          id == ModelId.textEmbedding;
      if (visionId &&
          (skipVlmEncoder || (cp?.isVisionSessionSkipped(id) ?? false))) {
        _log.info(
          '[$logTag] Skip $id (phone / vision session-skip '
          'skipVlmEncoder=$skipVlmEncoder)',
        );
        if (cp != null && id == ModelId.vlm) {
          cp.markVisionModelsSessionSkipped(
            reason: 'phone mode / vision session-skip at step',
          );
        }
        return;
      }

      if (id == ModelId.smartTurn && !VasCapability.smartTurnNeeded) {
        _log.info('[$logTag] Skip Smart Turn (own key: the agent ends turns)');
        return;
      }

      if (id == ModelId.vlm && !VisionPipelineConfig.captionEnabled) {
        _log.info('[$logTag] Skip VLM (raw-only vision tier)');
        return;
      }

      if (id == ModelId.imageEmbedding &&
          !VisionPipelineConfig.sceneGateEnabled) {
        _log.info('[$logTag] Skip MobileCLIP (vision tier)');
        return;
      }

      if (id == ModelId.textEmbedding &&
          !VisionPipelineConfig.captionEmbeddingEnabled) {
        _log.info('[$logTag] Skip Embedding Gemma (vision tier)');
        return;
      }

      if (id == ModelId.vlm && !VlmCapability.isPlatformVlmCapable) {
        _log.info('[$logTag] Skip VLM (iOS 17 or non-VLM platform)');
        if (mode == VasModelLoadMode.prefetch && cp != null) {
          await cp.markModelDiskCached(ModelId.vlm);
        }
        return;
      }

      if ((id == ModelId.imageEmbedding || id == ModelId.textEmbedding) &&
          !ImageSceneGateCapability.isSupported) {
        _log.info('[$logTag] Skip $id (scene gates N/A on this platform)');
        if (mode == VasModelLoadMode.prefetch && cp != null) {
          await cp.markModelDiskCached(id);
        }
        return;
      }

      if (shouldAbort?.call() == true) {
        _log.info('[$logTag] Aborted before $id (connect load priority)');
        return;
      }

      if (mode == VasModelLoadMode.prefetch &&
          cp != null &&
          cp.isModelDiskCached(id)) {
        _log.info('[$logTag] Prefetch skip $id (disk cached)');
        return;
      }

      if (mode == VasModelLoadMode.connect &&
          scope == VasModelLoadScope.vlmOnly &&
          cp != null &&
          cp.isModelDiskCached(id) &&
          id != ModelId.vlm) {
        _log.info('[$logTag] Vision disk prefetch skip $id (disk cached)');
        return;
      }

      if (isSessionOrConnectReady(id)) {
        _log.info('[$logTag] Skip $id (already resident)');
        if (mode == VasModelLoadMode.connect && progress != null) {
          progress.onPhase?.call(base, phase, halo);
          progress.onActiveModel?.call(id, base, slice);
          progress.onPhase?.call(base + slice, phase, halo);
          await Future<void>.delayed(const Duration(milliseconds: 180));
        }
        if ((mode == VasModelLoadMode.session ||
                mode == VasModelLoadMode.connect) &&
            cp != null) {
          await cp.markModelDiskCached(id);
        }
        return;
      }

      progress?.onPhase?.call(base, phase, halo);
      progress?.onActiveModel?.call(id, base, slice);

      try {
        await load();
        if (cp != null &&
            (mode == VasModelLoadMode.prefetch ||
                mode == VasModelLoadMode.session ||
                mode == VasModelLoadMode.connect)) {
          await cp.markModelDiskCached(id);
        }
      } catch (e, st) {
        _log.warning('[$logTag] Step $id failed (non-fatal): $e', e, st);
        final isVision =
            id == ModelId.vlm ||
            id == ModelId.imageEmbedding ||
            id == ModelId.textEmbedding;
        if (cp != null && isVision) {
          // Connect: one hard fail must not soft-lock voice forever.
          if (mode == VasModelLoadMode.connect) {
            cp.markVisionModelsSessionSkipped(
              reason: '$id connect load failed: $e',
            );
          } else {
            cp.recordVisionLoadFailure(id);
          }
        }
      }
    }

    // ── 1/8 VAD ─────────────────────────────────────────────────────────────
    await runStep(
      id: ModelId.vad,
      base: 0.0,
      slice: 0.08,
      phase: 'Loading Voice Listener (1/8)...',
      halo: 'Loading Listener...',
      load: () async {
        await registry.ensureReady(ModelId.vad);
        _log.info('[$logTag] VAD loaded');
        await prefetchInvalidateIfAllowed(ModelId.vad);
      },
    );

    // ── 2/N Wake Word ───────────────────────────────────────────────────────
    await runStep(
      id: ModelId.wakeWord,
      base: 0.08,
      slice: 0.07,
      phase: VasModelDisplayInfo.loadPhase(ModelId.wakeWord),
      halo: VasModelDisplayInfo.haloPhase(ModelId.wakeWord),
      load: () async {
        await registry.ensureReady(ModelId.wakeWord);
        _log.info('[$logTag] WakeWord loaded');
        await prefetchInvalidateIfAllowed(ModelId.wakeWord);
      },
    );

    // ── Smart-turn (with VAD/WW — before speech/vision) ─────────────────────
    await runStep(
      id: ModelId.smartTurn,
      base: 0.15,
      slice: 0.06,
      phase: VasModelDisplayInfo.loadPhase(ModelId.smartTurn),
      halo: VasModelDisplayInfo.haloPhase(ModelId.smartTurn),
      load: () async {
        try {
          await registry.ensureReady(ModelId.smartTurn);
          _log.info('[$logTag] Smart-turn ready');
          await prefetchInvalidateIfAllowed(ModelId.smartTurn);
        } catch (e, st) {
          _log.warning(
            '[$logTag] Smart-turn load failed — VAD silence fallback: $e',
            e,
            st,
          );
          try {
            await registry.stopAndResetModel(
              ModelId.smartTurn,
              allowDuringSessionLoad: true,
            );
          } catch (_) {}
          rethrow;
        }
      },
    );

    if (mode == VasModelLoadMode.session && onAfterWakeWordReady != null) {
      try {
        await onAfterWakeWordReady();
      } catch (e, st) {
        _log.warning(
          '[$logTag] onAfterWakeWordReady failed (non-fatal): $e',
          e,
          st,
        );
      }
    }

    if (!speechOnDevice) {
      _log.info('[$logTag] Hybrid tier — loading SpeakerId (no Whisper/TTS)');

      await runStep(
        id: ModelId.speakerId,
        base: 0.22,
        slice: 0.08,
        phase: VasModelDisplayInfo.loadPhase(ModelId.speakerId),
        halo: VasModelDisplayInfo.haloPhase(ModelId.speakerId),
        load: () async {
          await registry.ensureReady(ModelId.speakerId);
          _log.info('[$logTag] SpeakerId loaded (hybrid)');
          await prefetchInvalidateIfAllowed(ModelId.speakerId);
        },
      );

      // Own key: captions still run on this phone. The vision-only pass
      // skips every speech step.
      if (scope == VasModelLoadScope.full &&
          VlmCapability.runsWithOwnKey &&
          (includeVlmWarmCache || mode == VasModelLoadMode.prefetch)) {
        await run(
          registry: registry,
          mode: mode,
          checkpoint: checkpoint,
          progress: progress,
          logTag: logTag,
          scope: VasModelLoadScope.vlmOnly,
          shouldAbort: shouldAbort,
          skipVlmEncoder: skipVlmEncoder,
        );
      }
      return;
    }

    if (registry.usesAndroidResidentLayout) {
      _log.info('[$logTag] Android NPU: every model resident (no swaps)');
    } else {
      _log.info(
        '[$logTag] Whisper encoder + voice stay resident (no per-turn offload)',
      );
    }

    // ── 3/8 Whisper ─────────────────────────────────────────────────────────
    await runStep(
      id: ModelId.whisper,
      base: 0.16,
      slice: 0.20,
      phase: 'Loading Speech-to-Text (3/8)...',
      halo: 'Loading STT...',
      load: () async {
        try {
          await registry.ensureReady(ModelId.whisper);
          // Android: the listening layout puts Whisper + TTS on Hexagon
          // once both are registered (after the TTS step).
          if (!registry.usesAndroidResidentLayout) {
            await registry.ensureWhisperReadyForInference();
          }
          _log.info('[$logTag] Whisper registered');
          await prefetchInvalidateIfAllowed(ModelId.whisper);
          await unloadAfterLargeStepIfNeeded(id: ModelId.whisper);
        } catch (e) {
          _log.warning(
            '[$logTag] Whisper load failed: $e — invalidating and retrying',
          );
          try {
            await registry.stopAndResetModel(
              ModelId.whisper,
              allowDuringSessionLoad: true,
            );
            await Future<void>.delayed(const Duration(milliseconds: 800));
            await registry.ensureReady(ModelId.whisper);
            if (!registry.usesAndroidResidentLayout) {
              await registry.ensureWhisperReadyForInference();
            }
            _log.info('[$logTag] Whisper loaded on retry');
            await prefetchInvalidateIfAllowed(ModelId.whisper);
            await unloadAfterLargeStepIfNeeded(id: ModelId.whisper);
          } catch (e2) {
            _log.warning('[$logTag] Whisper retry also failed: $e2');
            rethrow;
          }
        }
      },
    );

    // ── 4/9 Speaker ID ──────────────────────────────────────────────────────
    await runStep(
      id: ModelId.speakerId,
      base: 0.36,
      slice: 0.07,
      phase: 'Loading Voice Profile (4/9)...',
      halo: 'Loading Voice Profile...',
      load: () async {
        await registry.ensureReady(ModelId.speakerId);
        _log.info('[$logTag] SpeakerId loaded');
        await prefetchInvalidateIfAllowed(ModelId.speakerId);
      },
    );

    // First-run: TTS compiles serially (no overlap). Warm path runs it in
    // the background — enrollment always waits until TTS is Ready (warm-up
    // included) so capture can arm immediately after the phrase.
    final serializeLargeFirstRun =
        (mode == VasModelLoadMode.session ||
            mode == VasModelLoadMode.connect) &&
        !ttsWasCached;

    Future<void>? ttsInFlight;
    final mayOverlapTts =
        (mode == VasModelLoadMode.connect ||
            mode == VasModelLoadMode.session) &&
        scope == VasModelLoadScope.full &&
        !isSessionOrConnectReady(ModelId.tts) &&
        !serializeLargeFirstRun;

    if (serializeLargeFirstRun &&
        scope == VasModelLoadScope.full &&
        !isSessionOrConnectReady(ModelId.tts)) {
      progress?.onPhase?.call(
        0.50,
        'Loading AI Voice (6/9)...',
        'Loading AI Voice...',
      );
      progress?.onActiveModel?.call(ModelId.tts, 0.50, 0.20);
      _log.info('[$logTag] First-run serial voice');
      try {
        await registry.ensureReady(ModelId.tts);
        if (!registry.statusOf(ModelId.tts).isReady) {
          throw StateError(
            'TTS ensureReady returned without Ready (first-run serial)',
          );
        }
        _log.info('[$logTag] TTS loaded (first-run serial)');
        if (cp != null) {
          await cp.markModelDiskCached(ModelId.tts);
        }
        await prefetchInvalidateIfAllowed(ModelId.tts);
        await unloadAfterLargeStepIfNeeded(id: ModelId.tts);
      } catch (e, st) {
        _log.warning('[$logTag] First-run TTS failed (non-fatal): $e', e, st);
      }
      progress?.onPhase?.call(
        0.70,
        'Loading AI Voice (6/9)...',
        'AI Voice Ready',
      );
    } else if (mayOverlapTts) {
      progress?.onPhase?.call(
        0.50,
        'Loading AI Voice (6/9)...',
        'Loading AI Voice...',
      );
      progress?.onActiveModel?.call(ModelId.tts, 0.50, 0.20);
      _log.info(
        '[$logTag] Voice ensureReady started in background '
        '(enrollment waits for Ready)',
      );
      ttsInFlight = () async {
        await registry.ensureReady(ModelId.tts);
        // Race / false-complete: never mark disk or fire ready unless resident.
        if (!registry.statusOf(ModelId.tts).isReady) {
          throw StateError(
            'TTS ensureReady returned without Ready (background)',
          );
        }
        _log.info('[$logTag] TTS loaded (background)');
        if (cp != null) {
          await cp.markModelDiskCached(ModelId.tts);
        }
        await unloadAfterLargeStepIfNeeded(id: ModelId.tts);
        // Android: put Whisper back on Hexagon. Connect does it
        // below; the Home session load returns before that point, so do it
        // here (before the notes model starts after this future).
        if (mode == VasModelLoadMode.session &&
            registry.usesAndroidResidentLayout) {
          await _prepareAndroidListeningLayout(registry, logTag);
        }
      }();
    }

    // Session voice-only: return once STT chain is resident; TTS continues
    // in background. Connect always awaits TTS before enrollment below.
    final ttsLeftInBackground =
        ttsInFlight != null &&
        mode == VasModelLoadMode.session &&
        !includeVlmWarmCache;

    // ── 6/9 TTS ─────────────────────────────────────────────────────────────
    if (ttsLeftInBackground) {
      _log.info(
        '[$logTag] Voice still loading — session load returns early '
        '(TTS completes in background; connect awaits Ready before enroll)',
      );
      unawaited(
        ttsInFlight
            .then((_) {
              if (!registry.statusOf(ModelId.tts).isReady) {
                _log.warning(
                  '[$logTag] Background TTS finished but not Ready — '
                  'skip ready hook',
                );
                return;
              }
              onBackgroundTtsReady?.call();
            })
            .catchError((Object e, StackTrace st) {
              _log.warning(
                '[$logTag] Background TTS failed (non-fatal): $e',
                e,
                st,
              );
            }),
      );
    } else if (ttsInFlight != null) {
      try {
        if (!registry.statusOf(ModelId.tts).isReady &&
            !(cp?.isModelDiskCached(ModelId.tts) ?? false)) {
          progress?.onPhase?.call(
            0.50,
            'Preparing voice...',
            'Preparing Voice...',
          );
        }
        await ttsInFlight;
        progress?.onPhase?.call(
          0.70,
          'Loading AI Voice (6/9)...',
          'AI Voice Ready',
        );
      } catch (e, st) {
        _log.warning('[$logTag] Background TTS failed (non-fatal): $e', e, st);
      }
    } else if (mode == VasModelLoadMode.prefetch ||
        (!serializeLargeFirstRun && !isSessionOrConnectReady(ModelId.tts))) {
      await runStep(
        id: ModelId.tts,
        base: 0.50,
        slice: 0.20,
        phase: 'Loading AI Voice (6/9)...',
        halo: 'Loading AI Voice...',
        load: () async {
          await registry.ensureReady(ModelId.tts);
          _log.info('[$logTag] TTS loaded');
          await prefetchInvalidateIfAllowed(ModelId.tts);
          await unloadAfterLargeStepIfNeeded(id: ModelId.tts);
        },
      );
    }

    if ((mode == VasModelLoadMode.connect ||
            mode == VasModelLoadMode.session) &&
        registry.usesAndroidResidentLayout) {
      await _prepareAndroidListeningLayout(registry, logTag);
    }

    // ── 7/9 Speaker split for notes (Nemotron, iOS + Android).
    // Part of the voice set: a note pressed right after connect must be live
    // from its first word, and its compile must land on the loading screen,
    // not in a live conversation (a native start freezes Dart). Prefetch
    // fetches it to disk like every other model. Connect waits for it after
    // TTS and before enrollment (one native start at a time): the
    // enrollment check needs every voice model Ready, Nemotron included, so
    // loading it later pushed the voice profile past the vision steps. The
    // Home session load brings it up in the background instead (end of this
    // pass), so wake-word listening is not held back.
    if (speechOnDevice && scope == VasModelLoadScope.full) {
      if (mode == VasModelLoadMode.prefetch) {
        await runStep(
          id: ModelId.nemotronDiarization,
          base: 0.70,
          slice: 0.04,
          phase: 'Loading Speaker Split (7/9)...',
          halo: 'Loading Speaker Split...',
          load: () async {
            await registry.ensureReady(ModelId.nemotronDiarization);
            _log.info('[$logTag] Nemotron downloaded / started');
            await prefetchInvalidateIfAllowed(ModelId.nemotronDiarization);
          },
        );
      } else if (mode == VasModelLoadMode.connect &&
          !registry.statusOf(ModelId.nemotronDiarization).isReady &&
          shouldAbort?.call() != true) {
        progress?.onPhase?.call(
          0.70,
          'Loading Speaker Split (7/9)...',
          'Loading Speaker Split...',
        );
        progress?.onActiveModel?.call(ModelId.nemotronDiarization, 0.70, 0.04);
        await _startResidentInBackground(
          id: ModelId.nemotronDiarization,
          registry: registry,
          checkpoint: cp,
          after: ttsInFlight,
          logTag: logTag,
        );
        progress?.onPhase?.call(
          0.74,
          'Loading Speaker Split (7/9)...',
          'Speaker Split Ready',
        );
      }

      // Memory tags (GLiNEREL, every build): same rules as Speaker Split,
      // right after it, so its compile lands on the loading screen too and
      // the first note or conversation finds it Ready.
      if (GlinerelVoiceModel.inBuild) {
        if (mode == VasModelLoadMode.prefetch) {
          await runStep(
            id: ModelId.glinerel,
            base: 0.74,
            slice: 0.01,
            phase: 'Loading Memory Tags...',
            halo: 'Loading Memory Tags...',
            load: () async {
              await registry.ensureReady(ModelId.glinerel);
              _log.info('[$logTag] GLiNEREL downloaded / started');
              await prefetchInvalidateIfAllowed(ModelId.glinerel);
            },
          );
        } else if (mode == VasModelLoadMode.connect &&
            !registry.statusOf(ModelId.glinerel).isReady &&
            shouldAbort?.call() != true) {
          progress?.onPhase?.call(
            0.74,
            'Loading Memory Tags...',
            'Loading Memory Tags...',
          );
          progress?.onActiveModel?.call(ModelId.glinerel, 0.74, 0.01);
          await _startResidentInBackground(
            id: ModelId.glinerel,
            registry: registry,
            checkpoint: cp,
            after: null,
            logTag: logTag,
          );
          progress?.onPhase?.call(
            0.75,
            'Loading Memory Tags...',
            'Memory Tags Ready',
          );
        }
      }
    }

    // Connect enrollment only after TTS Ready (warm-up is inside ensureReady).
    // Never enroll / reload TTS while claiming Ready if ensureReady failed —
    // that races a concurrent VLM warm and confuses the voice UI.
    if (mode == VasModelLoadMode.connect && onWhileTtsLoading != null) {
      if (!registry.statusOf(ModelId.tts).isReady) {
        _log.warning(
          '[$logTag] onWhileTtsLoading skipped — TTS not Ready '
          '(phase=${registry.statusOf(ModelId.tts).phase.name})',
        );
      } else {
        try {
          _log.info(
            '[$logTag] onWhileTtsLoading starting '
            '(TTS Ready — enroll then capture)',
          );
          await onWhileTtsLoading();
        } catch (e, st) {
          _log.warning(
            '[$logTag] onWhileTtsLoading failed (non-fatal): $e',
            e,
            st,
          );
        }
      }
    }

    // Vision steps: runStep applies phone session-skip + tier/capability skips.
    // Always enter runStep so a mid-run Phone switch is honored.
    await runStep(
      id: ModelId.vlm,
      base: 0.70,
      slice: 0.16,
      phase: 'Loading Vision Model (7/9)...',
      halo: 'Loading Vision...',
      runInVlmOnlyScope: !includeVlmWarmCache,
      load: () async {
        final vlmDiskCached = cp?.isModelDiskCached(ModelId.vlm) ?? false;
        final vlmReadyNow = registry.statusOf(ModelId.vlm).isReady;
        if (_vlmNpuWarmedThisProcess && vlmDiskCached && vlmReadyNow) {
          _log.info(
            '[$logTag] Skip VLM NPU touch — already warmed this process',
          );
          return;
        }
        // Disk already present: do NOT block connect on NPU compile/load.
        // First caption will ensureReady + load components (SDK pattern).
        // Still require download when missing so VLM is not skipped forever.
        // Error (stall timeout) must retry startModel — skipping left Reload
        // as a no-op until the user killed the app.
        // Background vlmOnly warm runs specifically while voice is quiet to
        // compile and park engines without blocking connect.
        // Connect is the exception: start + park here, before voice is ready
        // — the skip let a 215 s compile overlap the first conversation.
        if (mode != VasModelLoadMode.connect &&
            scope != VasModelLoadScope.vlmOnly &&
            vlmDiskCached &&
            !vlmReadyNow &&
            !registry.statusOf(ModelId.vlm).hasError) {
          _log.info(
            '[$logTag] VLM on disk — skip connect NPU warm '
            '(speak without waiting for compile)',
          );
          return;
        }
        if (vlmDiskCached && vlmReadyNow) {
          await registry.parkVlmEngines();
          _log.info(
            registry.usesAndroidResidentLayout
                ? '[$logTag] VLM already Ready (engines resident)'
                : '[$logTag] VLM already Ready — parked for connect',
          );
          _markVlmNpuWarmedThisProcess();
          return;
        }
        // Not on disk, or connect — download if needed, start + park once
        // before the speak gate.
        await registry.ensureReady(ModelId.vlm);
        _log.info('[$logTag] VLM downloaded / started');
        if (cp != null) {
          await cp.markModelDiskCached(ModelId.vlm);
        }
        // Match Stage VisionMonitor.boot: park engines; never re-ensure.
        await registry.parkVlmEngines();
        if (registry.statusOf(ModelId.vlm).isReady) {
          // Android keeps the engines resident; park is a no-op there.
          _log.info(
            registry.usesAndroidResidentLayout
                ? '[$logTag] VLM ready (engines resident)'
                : '[$logTag] VLM engines parked (tokenizer resident)',
          );
          _markVlmNpuWarmedThisProcess();
        } else {
          _log.warning(
            '[$logTag] VLM not Ready after park — soft-fail '
            '(disk kept; no re-ensure)',
          );
          resetVlmNpuWarmTouchForProcess();
          // Disk was marked — speak gate can pass; captions cold-start later.
        }
        if (Platform.isIOS) {
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
      },
    );

    // Prefetch / connect always; session when [includeVlmWarmCache] so voice +
    // vision finish in one go (avoids Settings load UI hide→flash→show).
    // Mid-session Phone switch: runStep no-ops via vision session-skip.
    final runVisionEmbeddings =
        mode == VasModelLoadMode.prefetch ||
        mode == VasModelLoadMode.connect ||
        (mode == VasModelLoadMode.session && includeVlmWarmCache);
    if (runVisionEmbeddings) {
      await runStep(
        id: ModelId.imageEmbedding,
        base: 0.88,
        slice: 0.06,
        phase: 'Loading Scene Gate (8/9)...',
        halo: 'Loading Scene Gate...',
        runInVlmOnlyScope: true,
        load: () async {
          // Download-only step. The scene gate owns the native slot; a start +
          // stop here frees it ("Unknown model" reload on the next frame).
          if (cp?.isModelDiskCached(ModelId.imageEmbedding) ?? false) {
            _log.info('[$logTag] MobileCLIP on disk — scene gate loads it');
            return;
          }
          await registry.ensureReady(ModelId.imageEmbedding);
          _log.info('[$logTag] MobileCLIP downloaded');
          await registry.stopAndResetModel(
            ModelId.imageEmbedding,
            allowDuringSessionLoad: true,
          );
        },
      );

      await runStep(
        id: ModelId.textEmbedding,
        base: 0.94,
        slice: 0.06,
        phase: 'Loading Caption Embedding (9/9)...',
        halo: 'Loading Caption Embedding...',
        runInVlmOnlyScope: true,
        load: () async {
          if (cp?.isModelDiskCached(ModelId.textEmbedding) ?? false) {
            _log.info(
              '[$logTag] Embedding Gemma on disk — scene gate loads it',
            );
            return;
          }
          await registry.ensureReady(ModelId.textEmbedding);
          _log.info('[$logTag] Embedding Gemma downloaded');
          await registry.stopAndResetModel(
            ModelId.textEmbedding,
            allowDuringSessionLoad: true,
          );
        },
      );
    }

    // Reload session-required large models after cold unload pass (no-op if warm).
    if (scope == VasModelLoadScope.full &&
        speechOnDevice &&
        (mode == VasModelLoadMode.session ||
            mode == VasModelLoadMode.connect)) {
      final reloadIds = <ModelId>[
        ModelId.whisper,
        // Skip deferred TTS here — awaiting would re-block the early return.
        if (!ttsLeftInBackground) ModelId.tts,
      ];
      var reloadedAny = false;
      for (final id in reloadIds) {
        if (shouldAbort?.call() == true) {
          _log.info('[$logTag] Aborted before resident reload of $id');
          return;
        }
        if (registry.statusOf(id).isReady) {
          continue;
        }
        try {
          _log.info('[$logTag] Reloading $id for resident session');
          await registry.ensureReady(id);
          reloadedAny = true;
          if (id == ModelId.whisper && !registry.usesAndroidResidentLayout) {
            await registry.ensureWhisperReadyForInference();
          }
        } catch (e, st) {
          _log.warning(
            '[$logTag] Resident reload of $id failed (non-fatal): $e',
            e,
            st,
          );
        }
      }
      // Android: the layout earlier skipped a Whisper/TTS that the cold
      // compile had unloaded — put them back on Hexagon now, not on the
      // first turn.
      if (reloadedAny && registry.usesAndroidResidentLayout) {
        await registry.ensureVoiceModelsResident();
      }

      // Home session load: the notes model comes up in the background after
      // the background TTS, never awaited here, so wake-word listening is
      // not held back. Connect awaited it above; it re-asks (same future, or
      // a fresh start after a failure) so a connect or rejoin is the retry.
      if (mode == VasModelLoadMode.session && shouldAbort?.call() != true) {
        final notesModel = _startResidentInBackground(
          id: ModelId.nemotronDiarization,
          registry: registry,
          checkpoint: cp,
          after: ttsInFlight,
          logTag: logTag,
        );
        unawaited(notesModel);
        // Memory tags (every build) after the notes model, the same way.
        if (GlinerelVoiceModel.inBuild) {
          unawaited(
            _startResidentInBackground(
              id: ModelId.glinerel,
              registry: registry,
              checkpoint: cp,
              after: notesModel,
              logTag: logTag,
            ),
          );
        }
      }
    }
  }
}
