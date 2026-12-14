import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/features/ai_models/services/model_storage_planner.dart';
import 'package:noa/features/ai_models/utils/qlip_call_trace.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/image_scene_gate_capability.dart';
import 'package:noa/core/utils/embedding_validation.dart';
import 'package:noa/core/utils/image_scene_similarity.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/image_caption_publish_payload.dart';
import 'package:noa/services/pending_caption_embed_queue.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'image_scene_gate_service.g.dart';

final _log = Logger('ImageSceneGateService');

/// Result of the MobileCLIP image gate (before VLM).
class ImageSceneGateResult {
  const ImageSceneGateResult({
    required this.trigger,
    this.similarity,
    this.threshold,
    this.reason = '',
  });

  final bool trigger;
  final double? similarity;
  final double? threshold;
  final String reason;
}

/// Embedding Gemma outcome for Dev Tools trace.
class GemmaEmbedTrace {
  const GemmaEmbedTrace({
    required this.embeddingDim,
    this.preview = const [],
    this.storedIndex,
    this.reason = '',
  });

  final int embeddingDim;
  final List<double> preview;
  final int? storedIndex;
  final String reason;
}

class StoredCaptionEmbedding {
  const StoredCaptionEmbedding({
    required this.captureTimestamp,
    required this.caption,
    required this.embedding,
  });

  final DateTime captureTimestamp;
  final String caption;
  final List<double> embedding;
}

/// Dev-tools / listener snapshot for passive capture embedding pipeline.
class ImageSceneGateSnapshot {
  const ImageSceneGateSnapshot({
    this.clipLoaded = false,
    this.gemmaLoaded = false,
    this.lastImageSimilarity,
    this.imageSkips = 0,
    this.vlmTriggers = 0,
    this.embeddingsStored = 0,
    this.preparingForConnect = false,
  });

  final bool clipLoaded;
  final bool gemmaLoaded;
  final double? lastImageSimilarity;
  final int imageSkips;
  final int vlmTriggers;
  final int embeddingsStored;

  /// Connect vision prep (VLM, CLIP, Gemma start + park) is running; voice
  /// is still held, so the connect loading UI must stay up.
  final bool preparingForConnect;

  ImageSceneGateSnapshot copyWith({
    bool? clipLoaded,
    bool? gemmaLoaded,
    double? lastImageSimilarity,
    int? imageSkips,
    int? vlmTriggers,
    int? embeddingsStored,
    bool? preparingForConnect,
  }) {
    return ImageSceneGateSnapshot(
      clipLoaded: clipLoaded ?? this.clipLoaded,
      gemmaLoaded: gemmaLoaded ?? this.gemmaLoaded,
      lastImageSimilarity: lastImageSimilarity ?? this.lastImageSimilarity,
      imageSkips: imageSkips ?? this.imageSkips,
      vlmTriggers: vlmTriggers ?? this.vlmTriggers,
      embeddingsStored: embeddingsStored ?? this.embeddingsStored,
      preparingForConnect: preparingForConnect ?? this.preparingForConnect,
    );
  }
}

/// One native Qlip slot whose start / infer / stop run strictly in order.
///
/// [isLoaded] only changes inside the serialized chain, so an infer can never
/// race a stop (the field "Unknown model: gemma_embed" crash) and two starts
/// never overlap. [acquire] / [release] mark embed work in flight or queued;
/// [unload] is a no-op while held.
///
/// Optional [park] frees the heavy engine parts but keeps the native model
/// started (e.g. Gemma keeps its tokenizer). It returns false when it fell
/// back to a full stop. [start] sees [isParked] and can reload just the parts.
class SerialModelSlot {
  SerialModelSlot({required this.start, required this.stop, this.park});

  final Future<void> Function() start;
  final Future<void> Function() stop;
  final Future<bool> Function()? park;

  bool _loaded = false;
  bool _parked = false;
  int _holds = 0;
  Future<void> _tail = Future<void>.value();

  bool get isLoaded => _loaded;
  bool get isHeld => _holds > 0;

  /// Native model still started with its engine parts unloaded.
  bool get isParked => _parked;

  void acquire() {
    _holds += 1;
  }

  void release() {
    if (_holds > 0) {
      _holds -= 1;
    }
  }

  Future<T> _serial<T>(Future<T> Function() op) {
    final result = _tail.then((_) => op());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<void> _startIfNeeded() async {
    if (_loaded) {
      return;
    }
    try {
      await start();
    } finally {
      _parked = false;
    }
    _loaded = true;
  }

  /// Starts the slot if needed. Throws when [start] fails.
  Future<void> ensureLoaded() => _serial(_startIfNeeded);

  /// Runs [op] against a loaded slot. When [isUnloadedError] matches (native
  /// slot freed behind our back), marks unloaded, restarts once and retries.
  Future<T> run<T>(
    Future<T> Function() op, {
    bool Function(Object error)? isUnloadedError,
    void Function(Object error)? onRetry,
  }) {
    return _serial(() async {
      await _startIfNeeded();
      try {
        return await op();
      } catch (e) {
        if (isUnloadedError == null || !isUnloadedError(e)) {
          rethrow;
        }
        onRetry?.call(e);
        _loaded = false;
        await _startIfNeeded();
        return op();
      }
    });
  }

  /// Stops the slot unless it is unloaded or held. Returns whether it stopped.
  ///
  /// [parkOnly] uses [park] (when set) instead of a full stop. A full unload
  /// also stops a parked slot.
  Future<bool> unload({bool parkOnly = false}) {
    return _serial(() async {
      if (_holds > 0) {
        return false;
      }
      if (!_loaded) {
        if (!_parked || parkOnly) {
          return false;
        }
        _parked = false;
        await stop();
        return true;
      }
      _loaded = false;
      final parkFn = park;
      if (parkOnly && parkFn != null) {
        _parked = await parkFn();
        return true;
      }
      _parked = false;
      await stop();
      return true;
    });
  }
}

/// MobileCLIP scene gate + Embedding Gemma caption embedding, on iOS and
/// Android devices that can run the VLM ([ImageSceneGateCapability]).
///
/// What runs follows the [VlmPipelineTier] (default `captionClipGemma`).
/// [prepareForConnect] loads the models the tier needs; the gate and embed
/// paths also load them on first use.
@Riverpod(keepAlive: true)
class ImageSceneGateService extends _$ImageSceneGateService {
  static const int _maxStoredEmbeddings = 50;
  static const int _gemmaPreviewCount = 4;

  late final SerialModelSlot _clip = SerialModelSlot(
    start: _startClip,
    stop: _stopClip,
  );
  late final SerialModelSlot _gemma = SerialModelSlot(
    start: _startGemma,
    stop: _stopGemma,
    park: _parkGemma,
  );

  /// Gemma engine component ids (tokenizer excluded), read once from
  /// `listModelComponents` after the first iOS start. Empty = park not
  /// possible, full stop/start is used.
  List<String>? _gemmaEngineComponentIds;
  bool get _clipLoaded => _clip.isLoaded;
  bool get _gemmaLoaded => _gemma.isLoaded;

  /// MobileCLIP is resident now (scoring a frame needs no start).
  bool get isClipLoaded => _clipLoaded;
  bool _embedBusy = false;
  bool _drainingEmbeds = false;

  /// An unload that [unloadModels] held back while Halo TTS owned the link.
  bool _unloadPendingAfterPlayback = false;

  /// Whether that held-back unload keeps models warm. A full request wins.
  bool _unloadPendingKeepWarm = false;
  List<double>? _lastImageEmbedding;

  int _imageSkips = 0;
  int _vlmTriggers = 0;
  int _rejectedEmbeddings = 0;

  /// Validation result for the most recent decoded vector (dev tools).
  EmbeddingCheck? _lastEmbeddingCheck;

  int get rejectedEmbeddingCount => _rejectedEmbeddings;
  EmbeddingCheck? get lastEmbeddingCheck => _lastEmbeddingCheck;

  final List<StoredCaptionEmbedding> _storedEmbeddings = [];

  /// Captions awaiting a Gemma embedding. Entries with
  /// [PendingCaptionEmbed.holdsCaption] are not published yet — they go out
  /// once, with the embedding, from [drainPendingEmbeds].
  final PendingCaptionEmbedQueue _pendingEmbeds = PendingCaptionEmbedQueue();

  int get pendingEmbedCount => _pendingEmbeds.length;

  /// Every caption publish claims its capture here first (exactly-once).
  final CaptionPublishLedger _publishLedger = CaptionPublishLedger();

  @override
  ImageSceneGateSnapshot build() => const ImageSceneGateSnapshot();

  void _syncSnapshot({double? lastImageSimilarity}) {
    state = state.copyWith(
      clipLoaded: _clipLoaded,
      gemmaLoaded: _gemmaLoaded,
      lastImageSimilarity: lastImageSimilarity,
      imageSkips: _imageSkips,
      vlmTriggers: _vlmTriggers,
      embeddingsStored: _storedEmbeddings.length,
    );
  }

  bool get _clipEnabled => UserPrefs().vlmSceneGateEnabled;
  bool get _gemmaEnabled => UserPrefs().vlmCaptionEmbeddingEnabled;
  bool get _narrativeUploadEnabled => UserPrefs().vlmEmbeddingUploadEnabled;
  bool get _shouldEmbedCaption => _gemmaEnabled || _narrativeUploadEnabled;

  /// Caption and embedding go to Narrative in one record: hold the caption
  /// until Gemma has embedded it.
  bool get _holdCaptionForEmbedding =>
      ImageSceneGateCapability.isSupported &&
      _shouldEmbedCaption &&
      _narrativeUploadEnabled &&
      VisionPipelineConfig.currentTier() == VlmPipelineTier.captionClipGemma;

  /// Loads CLIP, then Gemma, one at a time so a slow start or a freeze is
  /// pinned on one model. [includeGemma] false warms CLIP only: Gemma is the
  /// last pipeline step and loads in the idle embed drain.
  Future<void> ensureModelsLoaded({bool includeGemma = true}) async {
    if (!ImageSceneGateCapability.isSupported) {
      return;
    }
    if (_clipEnabled) {
      await _ensureClipLoaded();
    }
    if (includeGemma && (_gemmaEnabled || _narrativeUploadEnabled)) {
      await _ensureGemmaLoaded();
    }
    _syncSnapshot();
  }

  /// Connect holds voice while vision starts + parks (VLM in the connect load,
  /// then [prepareForConnect]). The connect loading UI stays up while set.
  void setConnectVisionPrep(bool active) {
    if (state.preparingForConnect != active) {
      state = state.copyWith(preparingForConnect: active);
    }
  }

  /// Whether [prepareForConnect] still has work: CLIP not started, or (iOS)
  /// Gemma not parked. Same conditions as [prepareForConnect] itself.
  bool get needsConnectPrep {
    if (!ImageSceneGateCapability.isSupported) {
      return false;
    }
    if (_clipEnabled && !_clipLoaded) {
      return true;
    }
    return Platform.isIOS &&
        (_gemmaEnabled || _narrativeUploadEnabled) &&
        !_gemma.isParked;
  }

  /// Connect, before voice is ready: start CLIP and Gemma (compiling here if
  /// the cache was dropped) and park Gemma, so a later embed is only a
  /// ~0.5 s unpark and nothing heavy starts mid conversation.
  Future<void> prepareForConnect() async {
    if (!ImageSceneGateCapability.isSupported) {
      return;
    }
    if (_clipEnabled) {
      final watch = Stopwatch()..start();
      final ok = await _ensureClipLoaded();
      _log.info(
        '[VISION_PREP] CLIP ${ok ? 'ready' : 'failed'} in '
        '${watch.elapsedMilliseconds} ms',
      );
    }
    // iOS: start then park (tokenizer warm). Android: start and keep it
    // resident — every model stays on Hexagon, and a full start per drain
    // costs seconds.
    if ((_gemmaEnabled || _narrativeUploadEnabled) &&
        !_gemma.isParked &&
        !(Platform.isAndroid && _gemmaLoaded)) {
      final watch = Stopwatch()..start();
      final ok = await _ensureGemmaLoaded();
      if (ok && Platform.isIOS) {
        await _gemma.unload(parkOnly: true);
      }
      _log.info(
        '[VISION_PREP] Gemma ${ok ? 'ready + parked' : 'failed'} in '
        '${watch.elapsedMilliseconds} ms (parked=${_gemma.isParked})',
      );
    }
    _syncSnapshot();
  }

  /// [keepWarm]: capture should resume soon (LiveKit auto-rejoin). CLIP stays
  /// loaded and Gemma parks (tokenizer kept, ~0.5 s unpark) — a full stop
  /// there cost a 23 s Gemma start mid reply. Teardown (logout, BLE gone,
  /// Phone mode) passes false.
  Future<void> unloadModels({bool keepWarm = false}) async {
    if (!ImageSceneGateCapability.isSupported) {
      return;
    }
    // `QlipSdk.stopModel` is synchronous on the iOS main thread: measured at
    // 6.2s for clip + gemma_embed. Run during a reply it empties the LC3
    // queue, so the glasses pad with comfort frames and restart the stream —
    // the chop testers hear. A LiveKit rejoin calls this mid-reply, so defer
    // until the audio is off the air; [flushPendingUnload] finishes the job.
    if (HaloAudioTxBridge.playbackOwnsGatt) {
      _unloadPendingKeepWarm = _unloadPendingAfterPlayback
          ? _unloadPendingKeepWarm && keepWarm
          : keepWarm;
      _unloadPendingAfterPlayback = true;
      _log.info('[SCENE_GATE] Model unload deferred — Halo TTS on the air');
      return;
    }
    if (keepWarm) {
      // Android keeps Gemma resident; a "park" there is a full stop.
      if (!Platform.isAndroid) {
        await _unloadGemma(parkOnly: true);
      }
    } else {
      await Future.wait([_unloadClip(), _unloadGemma()]);
    }
    _syncSnapshot();
  }

  /// Runs an unload that [unloadModels] deferred while TTS held the link.
  Future<void> flushPendingUnload() async {
    if (!_unloadPendingAfterPlayback || HaloAudioTxBridge.playbackOwnsGatt) {
      return;
    }
    _unloadPendingAfterPlayback = false;
    _log.info('[SCENE_GATE] Running deferred model unload — playback done');
    await unloadModels(keepWarm: _unloadPendingKeepWarm);
  }

  /// Free Embedding Gemma so it never overlaps an active voice turn.
  ///
  /// While a drain is running this defers to the drain loop: it exits on its
  /// own (its idle check fails) and unloads in its `finally`. The stop itself
  /// runs on [_gemma]'s serial chain, so it never overlaps an infer and is
  /// skipped if another embed acquired Gemma in the meantime.
  ///
  /// Android: no-op — Gemma stays resident with every other model (no
  /// component park there, so this would be a full stop + start per drain).
  Future<void> parkGemmaIfIdle() async {
    if (!ImageSceneGateCapability.isSupported || !_gemmaLoaded) {
      return;
    }
    if (Platform.isAndroid) {
      return;
    }
    if (_drainingEmbeds || _gemma.isHeld) {
      _log.info(
        '[SCENE_GATE] Gemma unload deferred — drain loop will release it',
      );
      return;
    }
    _log.info(
      '[SCENE_GATE] Parking Gemma — engine not kept resident between embeds',
    );
    final stopped = await _gemma.unload(parkOnly: true);
    if (!stopped && _gemmaLoaded) {
      _log.fine('[SCENE_GATE] Gemma unload skipped — embed resumed');
    }
    _syncSnapshot();
  }

  void resetSceneGateAndPublishHeldCaptions() {
    _lastImageEmbedding = null;
    _imageSkips = 0;
    _vlmTriggers = 0;
    _storedEmbeddings.clear();
    unawaited(_publishHeldCaptionsWithoutEmbedding(_pendingEmbeds.takeAll()));
    _syncSnapshot();
  }

  Future<ImageSceneGateResult> runClipSceneGate(
    Uint8List jpegBytes, {
    required DateTime captureTimestamp,
    int vlmQueueDepth = 0,
  }) async {
    if (!ImageSceneGateCapability.isSupported) {
      return const ImageSceneGateResult(trigger: true, reason: 'gate_disabled');
    }
    if (!_clipEnabled) {
      return const ImageSceneGateResult(trigger: true, reason: 'gate_off');
    }
    if (_embedBusy) {
      return const ImageSceneGateResult(
        trigger: true,
        reason: 'embed_busy_fail_open',
      );
    }

    File? tempFile;
    try {
      ref
          .read(vlmFrameLatencyTrackerProvider.notifier)
          .recordClipGate(captureTimestamp);
      final clipReady = await _ensureClipLoaded();
      if (!clipReady) {
        return const ImageSceneGateResult(
          trigger: true,
          reason: 'clip_load_failed',
        );
      }
      final latency = ref.read(vlmFrameLatencyTrackerProvider.notifier);
      latency.recordClipStart(captureTimestamp);
      tempFile = await _writeTempJpeg(jpegBytes);
      final emb = await _embedImage(tempFile.path);
      if (emb == null) {
        return const ImageSceneGateResult(
          trigger: true,
          reason: 'embed_failed',
        );
      }

      final threshold = UserPrefs().vlmSceneChangeThreshold;
      final sim = _lastImageEmbedding == null
          ? null
          : cosineSimilarity(emb, _lastImageEmbedding!);
      final changed = sim == null || sim < threshold;

      latency.recordClipEnd(
        captureAt: captureTimestamp,
        similarity: sim,
        changed: changed,
      );

      if (changed) {
        _lastImageEmbedding = emb;
        _vlmTriggers += 1;
        _syncSnapshot(lastImageSimilarity: sim);
        return ImageSceneGateResult(
          trigger: true,
          similarity: sim,
          threshold: threshold,
          reason: sim == null ? 'first_frame' : 'scene_changed',
        );
      }

      _imageSkips += 1;
      _syncSnapshot(lastImageSimilarity: sim);
      _log.fine(
        '[SCENE_GATE] Skip VLM — image sim ${sim.toStringAsFixed(3)} '
        '>= threshold ${threshold.toStringAsFixed(3)}',
      );
      return ImageSceneGateResult(
        trigger: false,
        similarity: sim,
        threshold: threshold,
        reason: 'scene_unchanged',
      );
    } catch (e, st) {
      _log.warning('[SCENE_GATE] Image gate error: $e\n$st');
      return ImageSceneGateResult(trigger: true, reason: 'error: $e');
    } finally {
      if (tempFile != null) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  /// Called after VLM caption completes.
  ///
  /// When Narrative upload + Gemma are on ([_holdCaptionForEmbedding]) the
  /// caption is held in [_pendingEmbeds] and published once, together with
  /// its embedding, at the true-idle drain. Otherwise the caption publishes
  /// immediately. Every failure path still publishes the caption (without
  /// embedding fields), so a caption is never lost to the embed step.
  Future<void> publishOrHoldCaption({
    required String caption,
    required DateTime captureTimestamp,
    required int vlmQueueDepth,
    required String deviceLabel,
    int? totalMs,
    int? inferMs,
    double? ttftSeconds,
    double? tokensPerSecond,
  }) async {
    final hasCaption = caption.trim().isNotEmpty;
    final holdCaption = hasCaption && _holdCaptionForEmbedding;
    if (!holdCaption) {
      await publishCaptionRecord(
        caption: caption,
        captureTimestamp: captureTimestamp,
        deviceLabel: deviceLabel,
        totalMs: totalMs,
        inferMs: inferMs,
        ttftSeconds: ttftSeconds,
        tokensPerSecond: tokensPerSecond,
      );
    }

    if (_shouldEmbedCaption && hasCaption) {
      final dropped = _pendingEmbeds.add(
        PendingCaptionEmbed(
          caption: caption,
          captureTimestamp: captureTimestamp,
          deviceLabel: deviceLabel,
          holdsCaption: holdCaption,
          totalMs: totalMs,
          inferMs: inferMs,
          ttftSeconds: ttftSeconds,
          tokensPerSecond: tokensPerSecond,
        ),
      );
      if (dropped.isNotEmpty) {
        _log.info(
          '[EMBED] Pending embed queue full — evicted ${dropped.length} '
          'oldest (held captions publish without embedding)',
        );
        await _publishHeldCaptionsWithoutEmbedding(dropped);
      }
    }

    _syncSnapshot();
  }

  /// Embeds queued captions with Gemma while [isStillIdle] holds.
  ///
  /// Called by [VisionLanguageService] once the caption queue is drained and
  /// no voice activity is running. Gemma loads once, embeds every pending
  /// caption, then unloads. A held caption publishes as ONE
  /// `user_image_caption` record with its embedding; if the embed fails (or
  /// embedding is no longer wanted) it publishes without embedding fields.
  Future<void> drainPendingEmbeds({
    required bool Function() isStillIdle,
  }) async {
    if (_drainingEmbeds || _pendingEmbeds.isEmpty) {
      return;
    }
    if (!ImageSceneGateCapability.isSupported || !_shouldEmbedCaption) {
      await _publishHeldCaptionsWithoutEmbedding(_pendingEmbeds.takeAll());
      return;
    }
    _drainingEmbeds = true;
    // Held for the whole drain so no unload lands between queued embeds.
    _gemma.acquire();
    try {
      while (_pendingEmbeds.isNotEmpty && isStillIdle()) {
        final pending = _pendingEmbeds.takeOldest()!;
        if (pending.holdsCaption && !_holdCaptionForEmbedding) {
          // Tier / upload toggled off since capture — no embedding wanted.
          await _publishHeldCaption(pending);
          continue;
        }
        ref
            .read(vlmFrameLatencyTrackerProvider.notifier)
            .recordEmbedStart(pending.captureTimestamp);
        final result = await embedAndStoreCaption(
          pending.caption,
          captureTimestamp: pending.captureTimestamp,
          keepGemmaLoaded: true,
          shouldAbort: () => !isStillIdle(),
        );
        final embedding = result.embedding;
        if (embedding == null || embedding.isEmpty) {
          if (!isStillIdle()) {
            // Voice preempted this embed mid-flight — nothing is lost:
            // put the caption back (unpublished) and retry when quiet.
            _pendingEmbeds.requeueFront(pending);
            break;
          }
          // Genuine embed failure: send the caption alone (backend embeds).
          await _publishHeldCaption(pending);
          continue;
        }
        // Never publish (or keep Gemma warm) into a voice turn — NPU + BLE
        // during Halo TTS is a primary chop source under phone pressure.
        if (!isStillIdle()) {
          _pendingEmbeds.requeueFront(pending);
          break;
        }
        ref
            .read(vlmFrameLatencyTrackerProvider.notifier)
            .recordEmbedEnd(
              captureAt: pending.captureTimestamp,
              embedDim: embedding.length,
            );
        await _publishHeldCaption(pending, embedding: embedding);
      }
    } finally {
      _gemma.release();
      _drainingEmbeds = false;
      await parkGemmaIfIdle();
      _syncSnapshot();
    }
  }

  /// Publishes a held caption (no-op for entries whose caption already went
  /// out on VLM complete). [embedding] rides in the same record when usable.
  Future<void> _publishHeldCaption(
    PendingCaptionEmbed pending, {
    List<double>? embedding,
  }) async {
    if (!pending.holdsCaption) {
      return;
    }
    await publishCaptionRecord(
      caption: pending.caption,
      captureTimestamp: pending.captureTimestamp,
      deviceLabel: pending.deviceLabel,
      totalMs: pending.totalMs,
      inferMs: pending.inferMs,
      ttftSeconds: pending.ttftSeconds,
      tokensPerSecond: pending.tokensPerSecond,
      embedding: embedding,
    );
  }

  Future<void> _publishHeldCaptionsWithoutEmbedding(
    List<PendingCaptionEmbed> entries,
  ) async {
    for (final pending in entries) {
      await _publishHeldCaption(pending);
    }
  }

  Future<({GemmaEmbedTrace? trace, List<double>? embedding})>
  embedAndStoreCaption(
    String caption, {
    DateTime? captureTimestamp,
    bool keepGemmaLoaded = false,
    bool Function()? shouldAbort,
  }) async {
    if (!ImageSceneGateCapability.isSupported || !_shouldEmbedCaption) {
      return (trace: null, embedding: null);
    }

    final trimmed = caption.trim();
    if (trimmed.isEmpty) {
      return (
        trace: const GemmaEmbedTrace(embeddingDim: 0, reason: 'empty'),
        embedding: null,
      );
    }

    _gemma.acquire();
    try {
      if (shouldAbort?.call() == true) {
        return (trace: null, embedding: null);
      }
      final gemmaWasWarm = _gemmaLoaded;
      final gemmaReady = await _ensureGemmaLoaded();
      if (gemmaReady && captureTimestamp != null) {
        ref
            .read(vlmFrameLatencyTrackerProvider.notifier)
            .recordGemmaReady(
              captureAt: captureTimestamp,
              wasWarm: gemmaWasWarm,
            );
      }
      if (!gemmaReady) {
        return (
          trace: const GemmaEmbedTrace(
            embeddingDim: 0,
            reason: 'gemma_load_failed',
          ),
          embedding: null,
        );
      }
      if (shouldAbort?.call() == true) {
        return (trace: null, embedding: null);
      }
      final emb = await _embedText(trimmed);
      if (shouldAbort?.call() == true) {
        return (trace: null, embedding: null);
      }
      if (emb == null) {
        return (
          trace: const GemmaEmbedTrace(embeddingDim: 0, reason: 'embed_failed'),
          embedding: null,
        );
      }

      _storedEmbeddings.add(
        StoredCaptionEmbedding(
          captureTimestamp: captureTimestamp ?? DateTime.now(),
          caption: trimmed,
          embedding: emb,
        ),
      );
      if (_storedEmbeddings.length > _maxStoredEmbeddings) {
        _storedEmbeddings.removeRange(
          0,
          _storedEmbeddings.length - _maxStoredEmbeddings,
        );
      }

      final storedIndex = _storedEmbeddings.length - 1;
      _syncSnapshot();
      return (
        trace: GemmaEmbedTrace(
          embeddingDim: emb.length,
          preview: emb.take(_gemmaPreviewCount).toList(growable: false),
          storedIndex: storedIndex,
          reason: 'stored',
        ),
        embedding: emb,
      );
    } catch (e, st) {
      _log.warning('[EMBED] Gemma error: $e\n$st');
      return (
        trace: GemmaEmbedTrace(embeddingDim: 0, reason: 'error: $e'),
        embedding: null,
      );
    } finally {
      // Do not keep Gemma resident between embeds / across voice turns.
      // Batch drains keep it loaded and unload once at the end.
      _gemma.release();
      if (!keepGemmaLoaded) {
        await parkGemmaIfIdle();
      }
    }
  }

  /// Routes caption publish by active [VlmPipelineTier].
  Future<void> publishCaptionByTier({
    required String caption,
    required DateTime captureTimestamp,
    required String deviceLabel,
    List<double>? embedding,
    int? totalMs,
    int? inferMs,
    double? ttftSeconds,
    double? tokensPerSecond,
  }) async {
    final tier = VisionPipelineConfig.currentTier();
    if (tier == VlmPipelineTier.rawOnly) {
      return;
    }

    await publishCaptionRecord(
      caption: caption,
      captureTimestamp: captureTimestamp,
      deviceLabel: deviceLabel,
      totalMs: totalMs,
      inferMs: inferMs,
      ttftSeconds: ttftSeconds,
      tokensPerSecond: tokensPerSecond,
      embedding: tier == VlmPipelineTier.captionClipGemma ? embedding : null,
    );
  }

  /// Publishes one on-device caption record to `user_image_caption`.
  ///
  /// Embedding fields are added only in [VlmPipelineTier.captionClipGemma]
  /// with Narrative upload on and a vector that passes [checkEmbedding] and
  /// has exactly [ModelConstants.gemmaEmbedDim] values; otherwise the caption
  /// goes out alone (Narrative embeds server-side). Each capture publishes at
  /// most once ([CaptionPublishLedger]). The assistant never receives this
  /// topic; it sees raw `user_image` only.
  Future<void> publishCaptionRecord({
    required String caption,
    required DateTime captureTimestamp,
    required String deviceLabel,
    int? totalMs,
    int? inferMs,
    double? ttftSeconds,
    double? tokensPerSecond,
    List<double>? embedding,
  }) async {
    if (VisionPipelineConfig.isRawOnly) {
      return;
    }
    if (caption.trim().isEmpty) {
      return;
    }

    List<double>? usableEmbedding;
    if (embedding != null &&
        embedding.isNotEmpty &&
        _narrativeUploadEnabled &&
        VisionPipelineConfig.currentTier() ==
            VlmPipelineTier.captionClipGemma) {
      // Defence in depth: parsing already rejects bad vectors, but this is
      // the last point before the bytes leave the device, so nothing
      // non-finite reaches Narrative even if a future caller builds a vector
      // another way. A rejected vector still sends the caption.
      final check = checkEmbedding(embedding);
      if (!check.isUsable) {
        _rejectedEmbeddings++;
        _log.warning(
          '[EMBED] Sending caption without embedding — ${check.diagnosis}',
        );
      } else if (!ImageCaptionPublishPayload.isNarrativeEmbeddingDim(
        embedding.length,
      )) {
        _rejectedEmbeddings++;
        _log.warning(
          '[EMBED] Sending caption without embedding — dim '
          '${embedding.length} != ${ModelConstants.gemmaEmbedDim}',
        );
      } else {
        usableEmbedding = embedding;
      }
    }

    // Claimed before the send: a throw after the bytes may have left never
    // leads to a second Narrative row for this capture.
    if (!_publishLedger.claim(captureTimestamp)) {
      _log.warning(
        '[NARRATIVE] Skipping duplicate caption publish '
        'ts=${captureTimestamp.millisecondsSinceEpoch}',
      );
      return;
    }

    String? embeddingB64;
    EmbeddingWireFingerprint? fingerprint;
    if (usableEmbedding != null) {
      final wireBytes = ImageCaptionPublishPayload.embeddingWireBytes(
        usableEmbedding,
      );
      embeddingB64 = base64Encode(wireBytes);
      fingerprint = fingerprintEmbeddingBytes(wireBytes);
    }

    final payload = ImageCaptionPublishPayload.captionRecord(
      caption: caption,
      captureTimestamp: captureTimestamp,
      uploadTimestamp: DateTime.now(),
      deviceLabel: deviceLabel,
      prompt: PipelineConfig.vlmDefaultCaptionPrompt,
      totalMs: totalMs,
      inferMs: inferMs,
      ttftSeconds: ttftSeconds,
      tokensPerSecond: tokensPerSecond,
      embeddingB64: embeddingB64,
      embeddingDim: usableEmbedding?.length,
      modelId: usableEmbedding == null
          ? null
          : ModelConstants.gemmaEmbedModelType,
    );

    try {
      if (!ref.mounted) {
        return;
      }
      final jsonText = jsonEncode(payload);
      final byteLength = utf8.encode(jsonText).length;
      await ref
          .read(liveKitControllerProvider.notifier)
          .sendTextStream(
            topic: LiveKitConfig.imageCaptionTopic,
            text: jsonText,
          );
      final embedLabel = usableEmbedding == null
          ? 'no embedding'
          : 'dim=${usableEmbedding.length}, b64=${embeddingB64!.length} chars';
      _log.info(
        '[NARRATIVE] ✓ Sent caption on ${LiveKitConfig.imageCaptionTopic} '
        '($embedLabel, payload=$byteLength bytes, '
        'ts=${captureTimestamp.millisecondsSinceEpoch})',
      );
      if (!ref.mounted) {
        return;
      }
      final latency = ref.read(vlmFrameLatencyTrackerProvider.notifier);
      latency.recordPublished(
        captureTimestamp,
        embeddingAttached: fingerprint != null,
      );
      if (fingerprint != null) {
        // Wire fingerprint for the NaN/Inf investigation: the receiver logs
        // the same after decode; a CRC mismatch is transport, not the model.
        _log.info(
          '[EMBED] Wire ts=${captureTimestamp.millisecondsSinceEpoch} '
          '${fingerprint.logLabel}',
        );
        latency.recordEmbedSent(
          captureAt: captureTimestamp,
          fingerprint: fingerprint,
        );
      }
    } catch (e, st) {
      _log.warning('[NARRATIVE] Caption upload failed: $e\n$st');
    }
  }

  /// Returns whether CLIP is resident. Download / start failures stay local
  /// so an unawaited [ensureModelsLoaded] cannot hit the Crashlytics zone.
  Future<bool> _ensureClipLoaded() async {
    if (_clipLoaded) {
      return true;
    }
    if (!_clipEnabled) {
      return false;
    }
    try {
      await _clip.ensureLoaded();
      return true;
    } catch (e, st) {
      _log.warning('[SCENE_GATE] CLIP load failed: $e\n$st');
      return false;
    }
  }

  /// iOS below 27: Apple pack first, HF fallback (see [IosAppleAssets]).
  Map<String, dynamic>? _withAppleAsset(ModelConfig model) {
    if (!Platform.isIOS) {
      return model.config;
    }
    return IosAppleAssets.withLocation(
      model.config,
      modelType: model.modelType,
      revision: model.revision ?? 'main',
    );
  }

  Future<void> _startClip() async {
    // Optional photo model: refused (not started) when there is no room.
    await ModelDownloadRoom.ensure(ModelId.imageEmbedding);
    final clip = modelConfigs[ModelId.imageEmbedding]!;
    await ModelUpdateService.takeBeforeLoad(
      modelType: clip.modelType,
      enginesPath: clip.enginesPath,
      startConfig: clip.config,
    );
    await traceQlipCall(
      'startModel',
      clip.modelName,
      () => QlipSdk.startModel(
        modelType: clip.modelType,
        modelName: clip.modelName,
        enginesPath: clip.enginesPath,
        revision: clip.revision ?? 'main',
        device: clip.device ?? PipelineConfig.vlmDevice,
        config: _withAppleAsset(clip),
      ),
    );
    _log.fine('[SCENE_GATE] MobileCLIP loaded');
    _markOnDisk(ModelId.imageEmbedding);
  }

  /// A started slot proves the model is on disk. Mark it so the background
  /// download step skips it — its start + stop would free this slot.
  void _markOnDisk(ModelId id) {
    try {
      final checkpoint = ModelPrefetchCheckpoint();
      if (checkpoint.isModelDiskCached(id)) {
        return;
      }
      unawaited(
        checkpoint.markModelDiskCached(id).catchError((Object e) {
          _log.warning('[SCENE_GATE] Disk checkpoint for $id failed: $e');
        }),
      );
    } catch (e) {
      _log.warning('[SCENE_GATE] Disk checkpoint for $id failed: $e');
    }
  }

  /// Returns whether Embedding Gemma is resident. Same fail-soft as CLIP.
  Future<bool> _ensureGemmaLoaded() async {
    if (_gemmaLoaded) {
      return true;
    }
    if (!_shouldEmbedCaption) {
      return false;
    }
    try {
      await _gemma.ensureLoaded();
      return true;
    } catch (e, st) {
      _log.warning('[SCENE_GATE] Gemma load failed: $e\n$st');
      return false;
    }
  }

  Future<void> _startGemma() async {
    final gemma = modelConfigs[ModelId.textEmbedding]!;
    final parkedIds = _gemmaEngineComponentIds;
    final parked = _gemma.isParked && parkedIds != null && parkedIds.isNotEmpty;
    if (!parked) {
      // Optional photo model: refused (not started) when there is no room.
      // A parked one is already on the phone and in memory.
      await ModelDownloadRoom.ensure(ModelId.textEmbedding);
    }
    if (parked) {
      final watch = Stopwatch()..start();
      try {
        await traceQlipCall(
          'loadModelComponents',
          gemma.modelName,
          () => QlipSdk.loadModelComponents(
            modelName: gemma.modelName,
            componentIds: parkedIds,
          ),
        );
        _log.info(
          '[GEMMA_PARK] unpark $parkedIds in ${watch.elapsedMilliseconds} ms',
        );
        return;
      } catch (e) {
        _log.warning(
          '[GEMMA_PARK] unpark failed after ${watch.elapsedMilliseconds} ms '
          '— full stop + start: $e',
        );
        await _stopGemma();
      }
    }
    await ModelUpdateService.takeBeforeLoad(
      modelType: gemma.modelType,
      enginesPath: gemma.enginesPath,
      startConfig: gemma.config,
    );
    final startWatch = Stopwatch()..start();
    await traceQlipCall(
      'startModel',
      gemma.modelName,
      () => QlipSdk.startModel(
        modelType: gemma.modelType,
        modelName: gemma.modelName,
        enginesPath: gemma.enginesPath,
        revision: gemma.revision ?? 'main',
        device: gemma.device ?? PipelineConfig.vlmDevice,
        config: _withAppleAsset(gemma),
      ),
    );
    _log.info(
      '[GEMMA_PARK] full start in ${startWatch.elapsedMilliseconds} ms',
    );
    _markOnDisk(ModelId.textEmbedding);
    if (Platform.isIOS && _gemmaEngineComponentIds == null) {
      await _readGemmaComponents(gemma.modelName);
    }
  }

  /// Logs Gemma's components once and keeps the non-tokenizer ids for park.
  Future<void> _readGemmaComponents(String modelName) async {
    try {
      final components = await QlipSdk.listModelComponents(
        modelName: modelName,
      );
      _log.info('[GEMMA] components: $components');
      final ids = <String>[];
      for (final c in components) {
        final id = c['id'];
        final kind = '${c['kind'] ?? ''}'.toLowerCase();
        if (id is! String || id.isEmpty) {
          continue;
        }
        if (id.toLowerCase().contains('tokenizer') ||
            kind.contains('tokenizer')) {
          continue;
        }
        ids.add(id);
      }
      _gemmaEngineComponentIds = ids;
      if (ids.isEmpty) {
        _log.info('[GEMMA_PARK] no engine components — full stop/start');
      }
    } catch (e) {
      _gemmaEngineComponentIds = const [];
      _log.info('[GEMMA] components: unavailable ($e) — full stop/start');
    }
  }

  /// Unloads only Gemma's engine components (tokenizer stays). Returns false
  /// when it had to fall back to a full stop.
  Future<bool> _parkGemma() async {
    final ids = _gemmaEngineComponentIds;
    if (ids == null || ids.isEmpty) {
      await _stopGemma();
      return false;
    }
    final watch = Stopwatch()..start();
    try {
      await traceQlipCall(
        'unloadModelComponents',
        ModelConstants.gemmaEmbedModelName,
        () => QlipSdk.unloadModelComponents(
          modelName: ModelConstants.gemmaEmbedModelName,
          componentIds: ids,
        ),
      );
      _log.info(
        '[GEMMA_PARK] park $ids in ${watch.elapsedMilliseconds} ms '
        '(tokenizer kept)',
      );
      return true;
    } catch (e) {
      _log.warning(
        '[GEMMA_PARK] park failed after ${watch.elapsedMilliseconds} ms '
        '— full stop: $e',
      );
      await _stopGemma();
      return false;
    }
  }

  Future<void> _unloadClip() async {
    await _clip.unload();
  }

  Future<void> _stopClip() async {
    try {
      await traceQlipCall(
        'stopModel',
        ModelConstants.clipModelName,
        () => QlipSdk.stopModel(modelName: ModelConstants.clipModelName),
      );
    } catch (e) {
      if (isUnknownNativeModelError(e)) {
        _log.fine('[SCENE_GATE] CLIP already unloaded natively');
      } else {
        _log.warning('[SCENE_GATE] CLIP unload error: $e');
      }
    }
  }

  /// Respects in-flight / drain holds — the drain unloads when it finishes.
  Future<void> _unloadGemma({bool parkOnly = false}) async {
    await _gemma.unload(parkOnly: parkOnly);
  }

  Future<void> _stopGemma() async {
    try {
      await traceQlipCall(
        'stopModel',
        ModelConstants.gemmaEmbedModelName,
        () => QlipSdk.stopModel(modelName: ModelConstants.gemmaEmbedModelName),
      );
    } catch (e) {
      if (isUnknownNativeModelError(e)) {
        _log.fine('[SCENE_GATE] Gemma already unloaded natively');
      } else {
        _log.warning('[SCENE_GATE] Gemma unload error: $e');
      }
    }
  }

  Future<List<double>?> _embedImage(String path) async {
    if (_embedBusy) {
      return null;
    }
    _embedBusy = true;
    try {
      final out = await _clip.run(
        () => QlipSdk.infer(
          modelName: ModelConstants.clipModelName,
          inputJson: {
            'inputs': {'image': path},
          },
        ),
        isUnloadedError: isUnknownNativeModelError,
        onRetry: (e) => _log.warning(
          '[SCENE_GATE] CLIP slot gone natively — reloading once: $e',
        ),
      );
      return _parseEmbedding(out);
    } catch (e) {
      // Local reload already tried; no registry restore (it would start the
      // slot outside [_clip]'s serial chain).
      _log.warning('[SCENE_GATE] CLIP infer failed: $e');
      return null;
    } finally {
      _embedBusy = false;
    }
  }

  Future<List<double>?> _embedText(String text) async {
    try {
      final out = await _gemma.run(
        () => QlipSdk.infer(
          modelName: ModelConstants.gemmaEmbedModelName,
          inputJson: {'text': text},
        ),
        isUnloadedError: isUnknownNativeModelError,
        onRetry: (e) => _log.warning(
          '[SCENE_GATE] Gemma slot gone natively — reloading once: $e',
        ),
      );
      return _parseEmbedding(out);
    } catch (e) {
      // Local reload already tried; no registry restore (it would start
      // Gemma outside [_gemma]'s serial chain and keep it resident).
      _log.warning('[SCENE_GATE] Gemma infer failed: $e');
      return null;
    }
  }

  List<double>? _parseEmbedding(List<Map<String, dynamic>> out) {
    if (out.isEmpty) {
      return null;
    }
    final map = out.first;

    final b64 = map['embedding_b64'];
    if (b64 is String && b64.isNotEmpty) {
      try {
        final bytes = base64Decode(b64);
        final dim = map['embedding_dim'] as int? ?? (bytes.length ~/ 4);
        if (dim <= 0 || bytes.length < dim * 4) {
          _log.warning(
            '[EMBED] embedding_b64 size mismatch '
            '(dim=$dim, bytes=${bytes.length})',
          );
          return null;
        }
        final bd = ByteData.sublistView(Uint8List.fromList(bytes));
        final vec = List<double>.filled(dim, 0, growable: false);
        for (var i = 0; i < dim; i++) {
          vec[i] = bd.getFloat32(i * 4, Endian.little);
        }
        return _validatedEmbedding(vec, source: 'embedding_b64');
      } catch (e) {
        _log.warning('[EMBED] embedding_b64 decode failed: $e');
      }
    }

    final raw = map['embedding'];
    if (raw is! List) {
      return null;
    }
    final vec = raw.map((e) => (e as num).toDouble()).toList(growable: false);
    return _validatedEmbedding(vec, source: 'embedding');
  }

  /// Rejects vectors that cannot be stored or published.
  ///
  /// Size checks above cannot see NaN or Inf, and a non-finite component
  /// survives base64 unchanged — so without this the bad vector reaches the
  /// backend and fails validation there instead of here. [EmbeddingCheck]
  /// reports whether the cause is the model, the decode, or empty inference.
  List<double>? _validatedEmbedding(
    List<double> embedding, {
    required String source,
  }) {
    final check = checkEmbedding(embedding);
    if (check.isUsable && !check.looksLikeDecodeMismatch) {
      _lastEmbeddingCheck = check;
      return embedding;
    }
    _lastEmbeddingCheck = check;
    _rejectedEmbeddings++;
    _log.warning('[EMBED] Rejected $source — ${check.diagnosis}');
    return null;
  }

  Future<File> _writeTempJpeg(Uint8List jpegBytes) async {
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/scene_gate_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    await file.writeAsBytes(jpegBytes, flush: true);
    return file;
  }
}
