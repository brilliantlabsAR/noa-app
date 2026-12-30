import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/image_scene_gate_capability.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/core/utils/vlm_capability.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/image_scene_gate_service.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vlm_caption_queue.dart';
import 'package:noa/services/vlm_capturing_idle_policy.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'vision_language_service.g.dart';

// =============================================================================
// VlmCaptionRecord — dev-tools history entry
// =============================================================================

/// One on-device VLM caption result tied to a captured frame.
class VlmCaptionRecord {
  const VlmCaptionRecord({
    required this.captureTimestamp,
    required this.deviceLabel,
    required this.jpegBytes,
    required this.caption,
    required this.totalMs,
    required this.inferMs,
    required this.completedAt,
    this.ttftSeconds,
    this.tokensPerSecond,
    this.success = true,
    this.errorMessage,
  });

  final DateTime captureTimestamp;
  final String deviceLabel;
  final Uint8List jpegBytes;
  final String caption;
  final int totalMs;
  final int inferMs;
  final DateTime completedAt;
  final double? ttftSeconds;
  final double? tokensPerSecond;
  final bool success;
  final String? errorMessage;
}

// =============================================================================
// VisionLanguageStatus
// =============================================================================

/// Observable state exposed to the DevTools UI and any listener.
enum VisionLanguageStatus { idle, captioning, error }

/// Riverpod snapshot for Dev Tools (status, queue depth, last caption + image).
class VisionLanguageSnapshot {
  const VisionLanguageSnapshot({
    this.status = VisionLanguageStatus.idle,
    this.queueDepth = 0,
    this.deferredBufferDepth = 0,
    this.lastCaption,
  });

  final VisionLanguageStatus status;
  final int queueDepth;
  final int deferredBufferDepth;
  final VlmCaptionRecord? lastCaption;

  VisionLanguageSnapshot copyWith({
    VisionLanguageStatus? status,
    int? queueDepth,
    int? deferredBufferDepth,
    VlmCaptionRecord? lastCaption,
  }) {
    return VisionLanguageSnapshot(
      status: status ?? this.status,
      queueDepth: queueDepth ?? this.queueDepth,
      deferredBufferDepth: deferredBufferDepth ?? this.deferredBufferDepth,
      lastCaption: lastCaption ?? this.lastCaption,
    );
  }
}

// =============================================================================
// VisionLanguageService
// =============================================================================

/// Pipeline B: on-device LFM2.5-VL captioning.
///
/// ### Voice gate contract
/// - **TTS wins instantly**: an in-flight caption is hard-cancelled the moment
///   the assistant starts speaking ([QlipSdk.cancelInferStream]).
/// - **STT holds Whisper**: while the user is speaking / STT is transcribing,
///   no caption starts (Whisper is never torn down for vision).
/// - **Whole conversation waits**: including [ConversationPhase.postResponse]
///   follow-ups. CLIP may still score each shot and enqueue scene changes.
/// - **VLM + Gemma run at capturing idle only**: [VoiceActivityPhase.listening]
///   and conversation [idle] / [timedOut] (Say Hey Noa). Same as the Gemma
///   pending-embed drain — never between turns.
/// - **Speech onset pauses captions, not Gemma**: talking to someone else only
///   starts wake-word scoring. Real voice intent (wake word, Halo button,
///   standby wake) stops both via [preemptForVoice].
@Riverpod(keepAlive: true)
class VisionLanguageService extends _$VisionLanguageService {
  static final _log = Logger('VisionLanguageService');

  final List<_EnqueuedFrame> _queue = [];
  final List<_EnqueuedFrame> _deferredBuffer = [];
  bool _processing = false;
  bool _wasEmbeddingBlocked = false;

  // In-flight caption stream (cancellable on TTS/STT preemption).
  String? _activeCaptionStreamId;
  bool _captionCancelled = false;
  StreamSubscription<Map<String, dynamic>>? _captionSub;
  Completer<void>? _captionStreamDone;

  double? _lastTtftSeconds;
  double? _lastTokensPerSecond;

  // Explicit voice intent (see [preemptForVoice]) and voice work the gate
  // signals do not cover (see [beginVoiceHold]).
  DateTime? _voicePreemptUntil;
  DateTime? _voicePreemptAt;
  String? _voicePreemptReason;
  Timer? _voicePreemptTimer;
  int _voiceHoldCount = 0;

  /// Last captioned frame, so the VLM park after the queue drains is
  /// attributed to it in the latency box.
  DateTime? _lastCaptionedCaptureAt;

  @override
  VisionLanguageSnapshot build() {
    ref.listen<ConversationPhase>(conversationCoordinatorProvider, (_, next) {
      recheckVoiceGate();
    });
    // Observer only: VAS reads this service (deferred-buffer flush), so a
    // ref.listen here would be a circular dependency. Container subscription
    // keeps the callback without the graph edge.
    final vasSub = ref.container.listen<VoiceActivityState>(
      voiceActivityServiceProvider,
      (prev, next) {
        if (prev?.phase != next.phase ||
            prev?.speechOnsetConfirmed != next.speechOnsetConfirmed ||
            prev?.deviceStandbyPaused != next.deviceStandbyPaused) {
          recheckVoiceGate();
        }
      },
    );
    ref.onDispose(vasSub.close);
    ref.listen<bool>(ttsAudioServiceProvider, (_, next) {
      recheckVoiceGate();
    });
    ref.listen<bool>(sttAudioServiceProvider, (_, next) {
      recheckVoiceGate();
    });
    // Ambient memory capture holds the NPU for the whole session — re-gate on
    // both edges so the deferred backlog drains only once it has ended.
    ref.listen<bool>(isNoteTakingActiveProvider, (_, next) {
      recheckVoiceGate();
    });
    ref.listen<bool>(agentSpeakingProvider, (_, next) {
      recheckVoiceGate();
    });
    // Resume drain/flush if work was paused while backgrounded (voice gate).
    ref.listen(appStateManagerProvider, (prev, next) {
      if (next.isForeground && prev?.isForeground == false) {
        recheckVoiceGate();
      }
    });
    ref.onDispose(() {
      _voicePreemptTimer?.cancel();
    });
    return const VisionLanguageSnapshot();
  }

  // ── Voice gate predicates ────────────────────────────────────────────────

  /// True while the assistant is speaking (or audio is streaming to the
  /// glasses). Vision must never contend with TTS — in-flight captions are
  /// cancelled the moment this turns true.
  bool isTtsBlockingVision() {
    if (ref.read(ttsAudioServiceProvider)) {
      return true;
    }
    if (ref.read(agentSpeakingProvider)) {
      return true;
    }
    if (ref.read(conversationCoordinatorProvider) ==
        ConversationPhase.agentSpeaking) {
      return true;
    }
    if (HaloAudioTxBridge.isSpeechTransmitting) {
      return true;
    }
    return false;
  }

  /// True while the user is speaking / STT is transcribing — Whisper stays
  /// resident and no caption starts.
  bool isSttHoldingWhisper() {
    if (ref.read(sttAudioServiceProvider)) {
      return true;
    }
    return ref.read(conversationCoordinatorProvider) ==
        ConversationPhase.userSpeaking;
  }

  /// True while a VLM caption must not run.
  ///
  /// CLIP may still gate frames. VLM waits for capturing idle (Say Hey Noa).
  bool isCaptionBlockedByVoice() => _isVoiceBlocking(forEmbedding: false);

  /// Like [isCaptionBlockedByVoice] for Gemma embeds, except plain speech onset
  /// (wake-word scoring) does not block — see
  /// [VlmCapturingIdlePolicy.canRunGemmaEmbed].
  bool _isVoiceBlockingEmbedding() => _isVoiceBlocking(forEmbedding: true);

  bool _isVoiceBlocking({required bool forEmbedding}) {
    if (_voiceHoldCount > 0 || _isVoicePreemptActive) {
      return true;
    }
    final vas = ref.read(voiceActivityServiceProvider);
    final phase = ref.read(conversationCoordinatorProvider);
    final ttsOrTxBlocking = isTtsBlockingVision();
    final sttHoldingWhisper = isSttHoldingWhisper();
    final noteTakingActive = ref.read(isNoteTakingActiveProvider);
    if (forEmbedding) {
      return !VlmCapturingIdlePolicy.canRunGemmaEmbed(
        phase: phase,
        vasPhase: vas.phase,
        ttsOrTxBlocking: ttsOrTxBlocking,
        sttHoldingWhisper: sttHoldingWhisper,
        deviceStandby: vas.deviceStandbyPaused,
        noteTakingActive: noteTakingActive,
      );
    }
    return !VlmCapturingIdlePolicy.canRunHeavyVision(
      phase: phase,
      vasPhase: vas.phase,
      ttsOrTxBlocking: ttsOrTxBlocking,
      sttHoldingWhisper: sttHoldingWhisper,
      deviceStandby: vas.deviceStandbyPaused,
      noteTakingActive: noteTakingActive,
    );
  }

  /// Which rule holds the caption gate, for logs only (the gate itself is
  /// [_isVoiceBlocking]). Locked-phone captions waited minutes with no clue
  /// which rule held them.
  String _captionBlockReason() {
    if (_voiceHoldCount > 0) {
      return 'voice hold';
    }
    if (_isVoicePreemptActive) {
      return 'voice preempt (${_voicePreemptReason ?? '?'})';
    }
    if (isTtsBlockingVision()) {
      return HaloAudioTxBridge.isSpeechTransmitting
          ? 'Halo audio TX'
          : 'TTS / agent speaking';
    }
    final vas = ref.read(voiceActivityServiceProvider);
    if (ref.read(isNoteTakingActiveProvider) && !vas.deviceStandbyPaused) {
      return 'note taking';
    }
    if (isSttHoldingWhisper() && !vas.deviceStandbyPaused) {
      return 'STT';
    }
    final phase = ref.read(conversationCoordinatorProvider);
    return 'conversation=${phase.name} vas=${vas.phase.name}'
        '${vas.deviceStandbyPaused ? ' standby' : ''}';
  }

  bool get _isVoicePreemptActive {
    final until = _voicePreemptUntil;
    return until != null && DateTime.now().isBefore(until);
  }

  /// Voice intent (wake word, Halo button, standby wake): stop heavy vision
  /// now instead of waiting for VAS / note-taking / STT state to change.
  ///
  /// Cancels an in-flight caption (a caption still loading aborts at its next
  /// voice check and restores Whisper), unloads Gemma, and restores Whisper
  /// when no caption owns the NPU. Holds for
  /// [PipelineConfig.vlmVoicePreemptHold], then re-checks the gate.
  void preemptForVoice(String reason) {
    final now = DateTime.now();
    _voicePreemptAt = now;
    _voicePreemptReason = reason;
    _voicePreemptUntil = now.add(PipelineConfig.vlmVoicePreemptHold);
    _voicePreemptTimer?.cancel();
    _voicePreemptTimer = Timer(PipelineConfig.vlmVoicePreemptHold, () {
      _voicePreemptTimer = null;
      recheckVoiceGate();
    });
    _log.info(
      '[VLM] Preempt for voice ($reason) — processing=$_processing '
      'captionStreaming=${_activeCaptionStreamId != null} '
      'pendingFrames=$totalPendingFrames',
    );
    recheckVoiceGate();
    if (!_processing && VisionPipelineConfig.captionEnabled) {
      // No caption owns the NPU — park any armed VLM engines and bring
      // Whisper back now. An in-flight caption does this on its abort path.
      unawaited(_parkVlmAndRestoreWhisper());
    }
    if (VisionPipelineConfig.captionEnabled &&
        VasCapability.isOnDeviceSpeechSupported()) {
      unawaited(_logWhisperReadyAfterPreempt(now, reason));
    }
  }

  /// Timing log: preempt → [stage] (caption cancel / load abort).
  void _logPreemptStage(String stage) {
    final at = _voicePreemptAt;
    if (at == null) {
      return;
    }
    final elapsed = DateTime.now().difference(at);
    if (elapsed > _preemptTimingWindow) {
      return;
    }
    _log.info(
      '[VLM] Preempt timing ($_voicePreemptReason): $stage '
      '+${elapsed.inMilliseconds}ms',
    );
  }

  static const Duration _preemptTimingWindow = Duration(seconds: 15);

  /// Timing log: preempt → Whisper registered with encoder loaded.
  Future<void> _logWhisperReadyAfterPreempt(
    DateTime startedAt,
    String reason,
  ) async {
    final registry = ref.read(modelRegistryProvider.notifier);
    bool whisperReady() =>
        registry.isWhisperEncoderLoaded &&
        (ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ?? false);

    if (whisperReady()) {
      _log.info('[VLM] Preempt timing ($reason): whisper already ready +0ms');
      return;
    }
    final deadline = startedAt.add(_preemptTimingWindow);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (!ref.mounted || !identical(_voicePreemptAt, startedAt)) {
        return;
      }
      if (whisperReady()) {
        _log.info(
          '[VLM] Preempt timing ($reason): whisper ready '
          '+${DateTime.now().difference(startedAt).inMilliseconds}ms',
        );
        return;
      }
    }
    _log.warning(
      '[VLM] Preempt timing ($reason): whisper not ready after '
      '${_preemptTimingWindow.inSeconds}s',
    );
  }

  Future<void> _parkVlmAndRestoreWhisper() async {
    final registry = ref.read(modelRegistryProvider.notifier);
    if (ref.read(modelLoadSessionGateProvider).isVlmCaptionActive) {
      return;
    }
    await registry.parkVlmEngines();
    _restoreWhisperInBackground(registry);
  }

  /// Holds heavy vision while voice work runs that the gate signals do not
  /// cover (e.g. the final Whisper pass after a note closes). Pair every call
  /// with [endVoiceHold].
  void beginVoiceHold(String reason) {
    _voiceHoldCount++;
    _log.fine('[VLM] Voice hold begin ($reason) count=$_voiceHoldCount');
    if (_voiceHoldCount == 1) {
      recheckVoiceGate();
    }
  }

  void endVoiceHold(String reason) {
    if (_voiceHoldCount == 0) {
      return;
    }
    _voiceHoldCount--;
    _log.fine('[VLM] Voice hold end ($reason) count=$_voiceHoldCount');
    if (_voiceHoldCount == 0) {
      recheckVoiceGate();
    }
  }

  /// Completes once no caption owns the NPU (a cancelled one has parked its
  /// engines), or after [timeout]. Opening a Whisper stream while the VLM
  /// engines unload froze the Dart event loop for 24 s on an iPhone 13.
  Future<void> whenIdle({Duration timeout = const Duration(seconds: 5)}) async {
    if (!_processing) {
      return;
    }
    final started = DateTime.now();
    final end = started.add(timeout);
    while (_processing && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    _log.info(
      '[VLM] whenIdle waited '
      '${DateTime.now().difference(started).inMilliseconds}ms '
      '(idle=${!_processing})',
    );
  }

  /// The Gemma embedding window: no caption running, no caption that could
  /// run now, and voice not blocking embeds.
  ///
  /// Captions go first. Pending frames only hold Gemma back while they can
  /// actually caption — speech onset pauses captions but not Gemma.
  bool _isTrueIdleForEmbedding() {
    if (_processing) {
      return false;
    }
    if (_isVoiceBlockingEmbedding()) {
      return false;
    }
    return totalPendingFrames == 0 || isCaptionBlockedByVoice();
  }

  /// Re-evaluate the gate after any voice-state change.
  ///
  /// - Embeds blocked: unload Gemma. Caption blocked: cancel in-flight caption.
  /// - Voice became quiet: resume the caption drain (one frame at a time).
  /// - Embedding idle: drain queued Gemma embeddings.
  void recheckVoiceGate() {
    final active = isCaptionBlockedByVoice();
    final embeddingBlocked = _isVoiceBlockingEmbedding();
    if (embeddingBlocked && !_wasEmbeddingBlocked) {
      unawaited(
        ref.read(imageSceneGateServiceProvider.notifier).parkGemmaIfIdle(),
      );
    }
    if (!embeddingBlocked && _wasEmbeddingBlocked) {
      // Voice is quiet again: run any scene-gate unload that was held back so
      // its synchronous stopModel would not stall a reply mid-playback.
      unawaited(
        ref.read(imageSceneGateServiceProvider.notifier).flushPendingUnload(),
      );
    }
    _wasEmbeddingBlocked = embeddingBlocked;

    if (active && _activeCaptionStreamId != null) {
      _cancelActiveCaption(
        isTtsBlockingVision()
            ? 'assistant started speaking'
            : 'you started speaking',
      );
    }

    if (!VisionPipelineConfig.captionEnabled) {
      return;
    }
    if (!active && !_processing && totalPendingFrames > 0) {
      flushDeferredBuffer(reason: 'voice-gate-clear');
      return;
    }
    if (!_processing) {
      _maybeDrainPendingEmbeds();
    }
  }

  String get lastCaption => state.lastCaption?.caption ?? '';
  int? get lastCaptionMs => state.lastCaption?.totalMs;
  double? get lastTtftSeconds => _lastTtftSeconds;
  double? get lastTokensPerSecond => _lastTokensPerSecond;
  int get queueDepth => _queue.length;

  int get deferredBufferDepth => _deferredBuffer.length;

  int get totalPendingFrames => _queue.length + _deferredBuffer.length;

  int get _deferredBufferBytes =>
      _deferredBuffer.fold<int>(0, (sum, f) => sum + f.jpegBytes.length);

  void _syncUi({VisionLanguageStatus? status, VlmCaptionRecord? lastCaption}) {
    state = state.copyWith(
      status: status,
      queueDepth: totalPendingFrames,
      deferredBufferDepth: _deferredBuffer.length,
      lastCaption: lastCaption,
    );
  }

  // ── Frame intake ─────────────────────────────────────────────────────────

  /// Hold a scene-changed frame while voice is busy. Whether raw `user_image`
  /// is also sent is decided at capture (`ImageCaptioningRpcPolicy`), never
  /// here.
  ///
  /// The buffer never blocks capture — over the cap it drops the oldest frame
  /// and keeps the newest.
  void bufferFrame(
    Uint8List jpegBytes,
    DateTime captureTimestamp, {
    required String deviceLabel,
  }) {
    if (!VisionPipelineConfig.captionEnabled) {
      return;
    }
    if (!VlmCapability.isSupported()) {
      return;
    }

    _deferredBuffer.add(
      _EnqueuedFrame(
        jpegBytes: Uint8List.fromList(jpegBytes),
        captureTimestamp: captureTimestamp,
        deviceLabel: deviceLabel,
      ),
    );
    ref
        .read(vlmFrameLatencyTrackerProvider.notifier)
        .recordDeferred(captureTimestamp);
    _log.fine(
      '[VLM] Buffered frame (deferred=${_deferredBuffer.length}, '
      'queue=${_queue.length})',
    );

    _capDeferredBuffer();
    _syncUi(status: state.status);

    // A quiet gap may already be open — start draining right away.
    if (!isCaptionBlockedByVoice() && !_processing) {
      flushDeferredBuffer(reason: 'buffered-while-quiet');
    }
  }

  void _capDeferredBuffer() {
    var dropped = 0;
    while (_deferredBuffer.isNotEmpty &&
        (_deferredBuffer.length > PipelineConfig.vlmDeferredBufferMaxFrames ||
            _deferredBufferBytes > PipelineConfig.vlmDeferredBufferMaxBytes)) {
      _deferredBuffer.removeAt(0);
      dropped++;
    }
    if (dropped > 0) {
      _log.info('[VLM] Deferred buffer capped — dropped $dropped oldest');
      _syncUi(status: state.status);
    }
  }

  /// Move deferred frames into the processing queue (post-conversation / idle).
  ///
  /// Frames drain one at a time: the queue tops up from the deferred buffer
  /// as each caption completes, so a long backlog never floods the queue.
  void flushDeferredBuffer({bool force = false, String reason = 'idle'}) {
    if (!VisionPipelineConfig.captionEnabled) {
      _deferredBuffer.clear();
      return;
    }
    if (totalPendingFrames == 0) {
      return;
    }
    // Never bypass the voice gate — Whisper stays resident for barge-in STT.
    if (isCaptionBlockedByVoice()) {
      _log.info(
        '[VLM] flushDeferredBuffer deferred — ${_captionBlockReason()} '
        '($reason, pending=$totalPendingFrames, '
        'app=${ref.read(appStateManagerProvider).isForeground ? 'fg' : 'bg'})',
      );
      return;
    }
    if (ref.read(isSpeakerEnrollmentBlockingProvider)) {
      _log.info(
        '[VLM] flushDeferredBuffer deferred — speaker enrollment ($reason)',
      );
      return;
    }

    if (_deferredBuffer.isNotEmpty) {
      _log.info(
        '[VLM] Draining ${_deferredBuffer.length} deferred frame(s) ($reason)',
      );
    }
    _topUpFromDeferred();

    if (!_processing && _queue.isNotEmpty) {
      _processNext();
    }
  }

  /// Tops up the processing queue from the deferred buffer (oldest first)
  /// without exceeding [PipelineConfig.vlmMaxQueueDepth].
  void _topUpFromDeferred() {
    if (_deferredBuffer.isEmpty) {
      return;
    }
    if (isCaptionBlockedByVoice()) {
      return;
    }
    var moved = 0;
    while (_deferredBuffer.isNotEmpty &&
        _queue.length < PipelineConfig.vlmMaxQueueDepth) {
      _queue.add(_deferredBuffer.removeAt(0));
      moved++;
    }
    if (moved > 0) {
      _syncUi(status: state.status);
    }
  }

  /// Discard pending deferred frames without processing (disconnect / rawOnly).
  void clearDeferredBuffer() {
    if (_deferredBuffer.isEmpty) {
      return;
    }
    _log.info('[VLM] Clearing ${_deferredBuffer.length} deferred frame(s)');
    _deferredBuffer.clear();
    _syncUi(status: state.status);
  }

  /// Enqueue a captured JPEG for immediate on-device captioning.
  void enqueue(
    Uint8List jpegBytes,
    DateTime captureTimestamp, {
    required String deviceLabel,
  }) {
    if (!VisionPipelineConfig.captionEnabled) {
      return;
    }
    if (!VlmCapability.isSupported()) {
      _log.fine('[VLM] Skipped — not VLM-capable');
      return;
    }

    _enqueueFrame(
      _EnqueuedFrame(
        jpegBytes: jpegBytes,
        captureTimestamp: captureTimestamp,
        deviceLabel: deviceLabel,
      ),
    );
    ref
        .read(vlmFrameLatencyTrackerProvider.notifier)
        .recordQueued(captureTimestamp);

    if (!_processing) {
      _processNext();
    }
  }

  void _enqueueFrame(_EnqueuedFrame frame, {bool fromDeferred = false}) {
    if (_queue.length >= PipelineConfig.vlmMaxQueueDepth) {
      final dropIndex = _processing ? 1 : 0;
      if (dropIndex < _queue.length) {
        _queue.removeAt(dropIndex);
        _log.warning(
          '[VLM] Queue full (max ${PipelineConfig.vlmMaxQueueDepth}) — '
          'dropped oldest pending frame',
        );
      }
    }

    _queue.add(frame);
    _log.fine(
      '[VLM] Enqueued frame (queue depth: ${_queue.length}'
      '${fromDeferred ? ', from deferred' : ''})',
    );
    _syncUi(
      status: _processing
          ? VisionLanguageStatus.captioning
          : VisionLanguageStatus.idle,
    );
  }

  // ── Serial caption drain ─────────────────────────────────────────────────

  void _processNext() {
    _topUpFromDeferred();

    if (_queue.isEmpty) {
      _processing = false;
      _syncUi(status: VisionLanguageStatus.idle);
      unawaited(_parkVlmWhenQueueIdle());
      return;
    }

    if (isCaptionBlockedByVoice()) {
      _processing = false;
      _syncUi(status: VisionLanguageStatus.idle);
      _log.fine(
        '[VLM] Drain paused — voice turn active (queue=${_queue.length})',
      );
      return;
    }

    _processing = true;
    final frame = _queue.first;

    _captionFrame(frame)
        .then((didComplete) {
          if (!didComplete) {
            // Frame left at head of queue; resume on foreground / voice-idle.
            _processing = false;
            _syncUi(status: VisionLanguageStatus.idle);
            return;
          }
          _removeCompletedFrame(frame);
          _processNext();
        })
        .catchError((Object e, StackTrace st) {
          _log.warning('[VLM] Caption error: $e\n$st');
          _recordCaptionFailure(frame, e);
          _syncUi(status: VisionLanguageStatus.error);
          _removeCompletedFrame(frame);
          _processNext();
        });
  }

  void _removeCompletedFrame(_EnqueuedFrame frame) {
    if (VlmCaptionQueue.removeCompletedFrame(_queue, frame)) {
      _log.fine(
        '[VLM] Removed completed frame from queue (depth=${_queue.length})',
      );
      return;
    }
    if (_queue.isEmpty) {
      return;
    }
    _log.warning(
      '[VLM] Completed frame is not queue head — leaving queue unchanged '
      '(depth=${_queue.length})',
    );
  }

  /// Returns `true` when the frame was captioned (caller may dequeue).
  /// Returns `false` when work was deferred/cancelled (frame stays queued).
  Future<bool> _captionFrame(_EnqueuedFrame frame) async {
    // Check before unloading whisper / starting VLM so a voice-turn race
    // does not tear down listening components for a no-op.
    if (isCaptionBlockedByVoice()) {
      _log.info('[VLM] Caption deferred — voice turn active (Whisper kept)');
      return false;
    }

    final registry = ref.read(modelRegistryProvider.notifier);
    final gate = ref.read(modelLoadSessionGateProvider);

    gate.beginVlmCaption();
    var captionGateHeld = true;
    try {
      // Re-check after scheduling — barge-in can land between gate and unload.
      if (isCaptionBlockedByVoice()) {
        _log.info(
          '[VLM] Caption aborted before Whisper unload — voice turn active',
        );
        return false;
      }
      final latency = ref.read(vlmFrameLatencyTrackerProvider.notifier);
      latency.recordCaptionPipelineStart(frame.captureTimestamp);
      await registry.unloadWhisperComponents();
      latency.recordVlmLoadStart(frame.captureTimestamp);
      if (isCaptionBlockedByVoice()) {
        _log.info(
          '[VLM] Caption aborted after Whisper unload — restoring STT path',
        );
        _restoreWhisperInBackground(registry);
        _logPreemptStage('caption aborted after whisper unload');
        return false;
      }

      final ready = await registry.ensureVlmReadyForInference();
      if (!ready) {
        if (isCaptionBlockedByVoice()) {
          _log.info('[VLM] Caption deferred — VLM load blocked (voice turn)');
          return false;
        }
        throw StateError('[VLM] Model not ready for inference');
      }
      // Voice may have started while the engines were loading — back off
      // before inference so TTS/STT never waits on the NPU.
      if (isCaptionBlockedByVoice()) {
        _log.info('[VLM] Caption aborted after VLM load — voice turn started');
        if (captionGateHeld) {
          gate.endVlmCaption();
          captionGateHeld = false;
        }
        await registry.parkVlmEngines();
        _restoreWhisperInBackground(registry);
        _logPreemptStage('caption aborted after vlm load (parked)');
        return false;
      }

      _log.info(
        '[VLM] Starting caption — device=${frame.deviceLabel} '
        'size=${frame.jpegBytes.length} bytes '
        'capture_ts=${frame.captureTimestamp.millisecondsSinceEpoch}',
      );

      _syncUi(status: VisionLanguageStatus.captioning);
      latency.recordCaptionStart(frame.captureTimestamp);

      final captionStart = DateTime.now();
      File? tempFile;

      try {
        tempFile = await _writeTempJpeg(
          frame.jpegBytes,
          frame.captureTimestamp,
        );

        final inferStart = DateTime.now();
        final captionResult = await _runCaptionStream(tempFile.path);

        if (captionResult.cancelled) {
          // Voice pipeline preempted — park engines, restore Whisper,
          // keep the frame queued for a quieter moment.
          if (captionGateHeld) {
            gate.endVlmCaption();
            captionGateHeld = false;
          }
          await registry.parkVlmEngines();
          _restoreWhisperInBackground(registry);
          _logPreemptStage('caption stream cancelled (parked)');
          _syncUi(status: VisionLanguageStatus.idle);
          return false;
        }

        final inferMs = DateTime.now().difference(inferStart).inMilliseconds;
        final totalMs = DateTime.now().difference(captionStart).inMilliseconds;
        final caption = captionResult.caption;

        if (caption.trim().isEmpty) {
          throw StateError('[VLM] Empty caption from inferStream');
        }

        _lastTtftSeconds = captionResult.ttftSeconds;
        _lastTokensPerSecond = captionResult.tokensPerSecond;
        latency.recordCaptionEnd(
          captureAt: frame.captureTimestamp,
          captionChars: caption.length,
          tokensPerSecond: _lastTokensPerSecond,
          ttftSeconds: _lastTtftSeconds,
        );

        if (captionGateHeld) {
          gate.endVlmCaption();
          captionGateHeld = false;
        }

        // Caption first, always. Gemma embedding queues for true idle —
        // the VLM stays armed (engines loaded) for any remaining frames and
        // parks in _parkVlmWhenQueueIdle once the queue drains.
        if (ImageSceneGateCapability.isSupported &&
            VisionPipelineConfig.sceneGateEnabled) {
          await ref
              .read(imageSceneGateServiceProvider.notifier)
              .publishOrHoldCaption(
                caption: caption,
                captureTimestamp: frame.captureTimestamp,
                vlmQueueDepth: totalPendingFrames,
                deviceLabel: frame.deviceLabel,
                totalMs: totalMs,
                inferMs: inferMs,
                ttftSeconds: _lastTtftSeconds,
                tokensPerSecond: _lastTokensPerSecond,
              );
        } else {
          await ref
              .read(imageSceneGateServiceProvider.notifier)
              .publishCaptionByTier(
                caption: caption,
                captureTimestamp: frame.captureTimestamp,
                deviceLabel: frame.deviceLabel,
                totalMs: totalMs,
                inferMs: inferMs,
                ttftSeconds: _lastTtftSeconds,
                tokensPerSecond: _lastTokensPerSecond,
              );
          if (UserPrefs().sceneGateModelsWarmOnCapture) {
            _logCaptionLocally(caption, totalMs, inferMs);
          }
        }

        _lastCaptionedCaptureAt = frame.captureTimestamp;
        _recordCaptionSuccess(
          frame: frame,
          caption: caption,
          totalMs: totalMs,
          inferMs: inferMs,
        );

        _syncUi(status: VisionLanguageStatus.idle);
        return true;
      } catch (e) {
        registry.markInferenceFailure(ModelId.vlm, e);
        latency.recordOutcome(
          captureAt: frame.captureTimestamp,
          outcome: VlmFrameOutcome.failed,
          note: e.toString(),
        );
        _recordCaptionFailure(frame, e);
        _syncUi(status: VisionLanguageStatus.error);
        rethrow;
      } finally {
        if (tempFile != null) {
          try {
            await tempFile.delete();
          } catch (_) {}
        }
      }
    } finally {
      if (captionGateHeld) {
        gate.endVlmCaption();
      }
    }
  }

  /// One-shot caption for a MiniApp `caption` step.
  ///
  /// Same gates and order as [_captionFrame] (caption gate, Whisper unload,
  /// VLM arm, infer, park + Whisper restore) but returns the text instead of
  /// publishing it, and never touches the ambient queue. Returns null when
  /// VLM is unsupported, a voice turn preempts, an ambient caption is already
  /// in flight, or inference fails — the caller fails the step.
  Future<String?> captionImageForMiniApp(
    Uint8List jpegBytes, {
    String prompt = PipelineConfig.vlmDefaultCaptionPrompt,
  }) async {
    if (!VlmCapability.isSupported()) {
      _log.info('[VLM] MiniApp caption skipped — not VLM-capable');
      return null;
    }
    if (_processing || _activeCaptionStreamId != null) {
      _log.info('[VLM] MiniApp caption skipped — ambient caption in flight');
      return null;
    }
    if (_isMiniAppVoiceBlocking()) {
      _log.info('[VLM] MiniApp caption skipped — voice turn active');
      return null;
    }

    final registry = ref.read(modelRegistryProvider.notifier);
    final gate = ref.read(modelLoadSessionGateProvider);
    gate.beginVlmCaption();
    _processing = true;
    File? tempFile;
    try {
      await registry.unloadWhisperComponents();
      if (_isMiniAppVoiceBlocking()) {
        _log.info('[VLM] MiniApp caption aborted — voice turn started');
        return null;
      }
      final ready = await registry.ensureVlmReadyForInference();
      if (!ready) {
        _log.warning('[VLM] MiniApp caption — VLM not ready');
        return null;
      }
      if (_isMiniAppVoiceBlocking()) {
        _log.info('[VLM] MiniApp caption aborted after VLM load — voice');
        return null;
      }
      _syncUi(status: VisionLanguageStatus.captioning);
      tempFile = await _writeTempJpeg(jpegBytes, DateTime.now());
      final result = await _runCaptionStream(tempFile.path, prompt: prompt);
      if (result.cancelled) {
        _log.info('[VLM] MiniApp caption cancelled by voice');
        return null;
      }
      final caption = result.caption.trim();
      if (caption.isEmpty) {
        _log.warning('[VLM] MiniApp caption empty');
        return null;
      }
      _lastTtftSeconds = result.ttftSeconds;
      _lastTokensPerSecond = result.tokensPerSecond;
      return caption;
    } catch (e) {
      registry.markInferenceFailure(ModelId.vlm, e);
      _log.warning('[VLM] MiniApp caption failed: $e');
      return null;
    } finally {
      if (tempFile != null) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      gate.endVlmCaption();
      _processing = false;
      _syncUi(status: VisionLanguageStatus.idle);
      await registry.parkVlmEngines();
      _restoreWhisperInBackground(registry);
    }
  }

  /// A mini-app run owns the session (VAS is suspended for its overlay), so
  /// only real TTS / STT work blocks its caption — not the voice preempt hold
  /// that a standby wake or button sets for ambient captions. A run that
  /// wakes the glasses would otherwise hit that hold and fail its caption.
  bool _isMiniAppVoiceBlocking() =>
      isTtsBlockingVision() || isSttHoldingWhisper();

  void _restoreWhisperInBackground(ModelRegistry registry) {
    if (registry.usesAndroidResidentLayout) {
      // Android: Whisper never leaves Hexagon for vision.
      return;
    } else if (!VasCapability.isOnDeviceSpeechSupported() &&
        !(ref.read(modelRegistryProvider)[ModelId.whisper]?.isReady ?? false)) {
      // Own key: the agent does speech-to-text, no Whisper to bring back.
      return;
    } else {
      registry.loadWhisperComponentsInBackground();
    }
  }

  /// Parks the VLM engines (tokenizer stays resident) once the queue drains,
  /// restores Whisper for listening, then drains Gemma embeds at true idle.
  Future<void> _parkVlmWhenQueueIdle() async {
    if (_queue.isNotEmpty) {
      return;
    }
    final gate = ref.read(modelLoadSessionGateProvider);
    if (gate.isVlmCaptionActive) {
      return;
    }
    final registry = ref.read(modelRegistryProvider.notifier);
    final parkStart = DateTime.now();
    await registry.parkVlmIfIdle(captionQueueEmpty: true);
    final lastCaptured = _lastCaptionedCaptureAt;
    if (lastCaptured != null) {
      _lastCaptionedCaptureAt = null;
      ref
          .read(vlmFrameLatencyTrackerProvider.notifier)
          .recordVlmPark(
            captureAt: lastCaptured,
            startAt: parkStart,
            endAt: DateTime.now(),
          );
    }
    if (VisionPipelineConfig.captionEnabled) {
      _restoreWhisperInBackground(registry);
    }
    _maybeDrainPendingEmbeds();
  }

  /// Kick the Gemma pending-embed drain when truly idle (captions done,
  /// no voice activity).
  void _maybeDrainPendingEmbeds() {
    if (!ImageSceneGateCapability.isSupported) {
      return;
    }
    if (!_isTrueIdleForEmbedding()) {
      return;
    }
    unawaited(
      ref
          .read(imageSceneGateServiceProvider.notifier)
          .drainPendingEmbeds(isStillIdle: _isTrueIdleForEmbedding),
    );
  }

  // ── Cancellable caption stream ───────────────────────────────────────────

  /// Cancels the in-flight caption stream so the voice pipeline never waits.
  void _cancelActiveCaption(String reason) {
    final streamId = _activeCaptionStreamId;
    if (streamId == null) {
      return;
    }
    _captionCancelled = true;
    unawaited(
      QlipSdk.cancelInferStream(
        streamId: streamId,
        modelName: ModelConstants.vlmModelName,
      ),
    );
    unawaited(_captionSub?.cancel());
    _captionSub = null;
    final done = _captionStreamDone;
    if (done != null && !done.isCompleted) {
      done.complete();
    }
    _log.info('[VLM] Caption cancelled — $reason');
  }

  Future<_CaptionStreamResult> _runCaptionStream(
    String imagePath, {
    String prompt = PipelineConfig.vlmDefaultCaptionPrompt,
  }) async {
    final streamId = 'vlm_caption_${DateTime.now().microsecondsSinceEpoch}';
    _activeCaptionStreamId = streamId;
    _captionCancelled = false;

    final stream = QlipSdk.inferStream(
      modelName: ModelConstants.vlmModelName,
      streamId: streamId,
      inputJson: <String, dynamic>{
        'inputs': <String, dynamic>{
          'image': imagePath,
          'prompt': prompt,
          'preset': PipelineConfig.vlmPreset,
          'max_new_tokens': PipelineConfig.vlmMaxNewTokens,
          'temperature': PipelineConfig.vlmTemperature,
          'min_p': PipelineConfig.vlmMinP,
          'repetition_penalty': PipelineConfig.vlmRepetitionPenalty,
        },
      },
    );

    final buffer = StringBuffer();
    final captionStart = DateTime.now();
    DateTime? firstTokenAt;
    DateTime? lastTokenAt;
    var deltaCount = 0;
    int? generatedTokens;

    final done = Completer<void>();
    _captionStreamDone = done;
    _captionSub = stream.listen(
      (chunk) {
        final delta = chunk['delta']?.toString() ?? '';
        if (delta.isNotEmpty) {
          final now = DateTime.now();
          firstTokenAt ??= now;
          lastTokenAt = now;
          deltaCount += 1;
          buffer.write(delta);
        }

        final gt = chunk['generated_tokens'];
        if (gt is num) {
          generatedTokens = gt.toInt();
        }
        if (chunk['is_final'] == true && !done.isCompleted) {
          done.complete();
        }
      },
      onDone: () {
        if (!done.isCompleted) {
          done.complete();
        }
      },
      onError: (Object e, StackTrace st) {
        if (!done.isCompleted) {
          done.completeError(e, st);
        }
      },
      cancelOnError: true,
    );

    try {
      await done.future;
    } finally {
      unawaited(_captionSub?.cancel());
      _captionSub = null;
      _activeCaptionStreamId = null;
      _captionStreamDone = null;
    }

    if (_captionCancelled) {
      return const _CaptionStreamResult(caption: '', cancelled: true);
    }

    double? ttftSeconds;
    if (firstTokenAt != null) {
      ttftSeconds =
          firstTokenAt!.difference(captionStart).inMilliseconds / 1000.0;
    }

    double? tokensPerSecond;
    final n = generatedTokens ?? deltaCount;
    if (firstTokenAt != null && lastTokenAt != null && n > 1) {
      final decodeSecs =
          lastTokenAt!.difference(firstTokenAt!).inMilliseconds / 1000.0;
      if (decodeSecs > 0) {
        tokensPerSecond = (n - 1) / decodeSecs;
      }
    }

    return _CaptionStreamResult(
      caption: buffer.toString(),
      ttftSeconds: ttftSeconds,
      tokensPerSecond: tokensPerSecond,
    );
  }

  Future<File> _writeTempJpeg(Uint8List jpegBytes, DateTime timestamp) async {
    final dir = await getTemporaryDirectory();
    final filename = 'vlm_input_${timestamp.millisecondsSinceEpoch}.jpg';
    final file = File('${dir.path}/$filename');
    await file.writeAsBytes(jpegBytes, flush: true);
    return file;
  }

  void _logCaptionLocally(String caption, int totalMs, int inferMs) {
    _log.info(
      '[VLM] ✓ Local result (caption send disabled)\n'
      '  caption: ${caption.length > 120 ? '${caption.substring(0, 120)}…' : caption}\n'
      '  total:   ${totalMs}ms\n'
      '  infer:   ${inferMs}ms',
    );
  }

  void _recordCaptionSuccess({
    required _EnqueuedFrame frame,
    required String caption,
    required int totalMs,
    required int inferMs,
  }) {
    _syncUi(
      lastCaption: VlmCaptionRecord(
        captureTimestamp: frame.captureTimestamp,
        deviceLabel: frame.deviceLabel,
        jpegBytes: Uint8List.fromList(frame.jpegBytes),
        caption: caption,
        totalMs: totalMs,
        inferMs: inferMs,
        completedAt: DateTime.now(),
        ttftSeconds: _lastTtftSeconds,
        tokensPerSecond: _lastTokensPerSecond,
      ),
    );
  }

  void _recordCaptionFailure(_EnqueuedFrame frame, Object error) {
    _syncUi(
      lastCaption: VlmCaptionRecord(
        captureTimestamp: frame.captureTimestamp,
        deviceLabel: frame.deviceLabel,
        jpegBytes: Uint8List.fromList(frame.jpegBytes),
        caption: '',
        totalMs: 0,
        inferMs: 0,
        completedAt: DateTime.now(),
        success: false,
        errorMessage: error.toString(),
      ),
    );
  }
}

class _EnqueuedFrame {
  const _EnqueuedFrame({
    required this.jpegBytes,
    required this.captureTimestamp,
    required this.deviceLabel,
  });

  final Uint8List jpegBytes;
  final DateTime captureTimestamp;
  final String deviceLabel;
}

class _CaptionStreamResult {
  const _CaptionStreamResult({
    required this.caption,
    this.cancelled = false,
    this.ttftSeconds,
    this.tokensPerSecond,
  });

  final String caption;
  final bool cancelled;
  final double? ttftSeconds;
  final double? tokensPerSecond;
}
