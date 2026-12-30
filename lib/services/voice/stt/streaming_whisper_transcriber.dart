import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/utils/qlip_infer_audio_input.dart';
import 'package:noa/features/ai_models/ai_models.dart';
import 'package:noa/services/voice/whisper_stream_session.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

/// Streaming Whisper for one clip — TheStage `infer_stream` (AppleSDK eaaa928,
/// AndroidSDK 059e078).
///
/// Owns the [WhisperStreamSession] lifecycle: open once Whisper is ready
/// (audio queued before that is kept), pump new audio as it arrives, report
/// running text, and hand the session to finish. Any SDK failure is reported
/// through `onUnavailable`; the caller's capture buffer still holds the whole
/// clip, so it runs one whole-clip Whisper pass at finish instead.
class StreamingWhisperTranscriber {
  StreamingWhisperTranscriber({
    required Future<bool> Function() ensureWhisperReady,
    required String Function() language,
    required bool Function() isMounted,
  }) : _ensureWhisperReady = ensureWhisperReady,
       _language = language,
       _isMounted = isMounted;

  static final _log = Logger('STT');
  static const _whisperModel = ModelConstants.whisperModelName;

  /// Pump the live stream once this much audio has queued.
  static const int _pumpSamples = PipelineConfig.whisperStreamPumpMs * 16;

  static int _ordinal = 0;

  final Future<bool> Function() _ensureWhisperReady;
  final String Function() _language;
  final bool Function() _isMounted;

  WhisperStreamSession? _session;
  Timer? _pumpTimer;
  int _generation = 0;

  /// A live stream owns the open clip.
  bool get isActive => _session != null;

  /// The live stream's closed segments (empty without one).
  String get committedText => _session?.committedText ?? '';

  /// The live stream's open tail (empty without one).
  String get partialText => _session?.partialText ?? '';

  /// Open a stream seeded with [seed] (the clip captured so far). [onText]
  /// receives committed + partial text — only while this stream is current
  /// when [textWhileCurrentOnly], otherwise also during its final flush;
  /// [onUnavailable] fires once if the SDK refuses or breaks it.
  void start({
    required List<double> seed,
    required void Function(String text) onText,
    required void Function(String reason) onUnavailable,
    bool textWhileCurrentOnly = true,
  }) {
    _ordinal++;
    final session = WhisperStreamSession(
      streamId:
          '${_whisperModel}_${DateTime.now().microsecondsSinceEpoch}_$_ordinal',
      open: (id, options, onStarted) => QlipSdk.inferStream(
        modelName: _whisperModel,
        inputJson: options,
        streamId: id,
        onStarted: onStarted,
      ),
      append: (id, samples) => QlipSdk.appendInferStream(
        modelName: _whisperModel,
        streamId: id,
        // Typed float32 tensor on both platforms. Android's whole-clip
        // `infer` wants a raw Float64List, but its stream append takes the
        // same typed map as Apple (AndroidSDK example `_typedAudio`).
        inputJson: {'audio': qlipInferTypedAudioTensor(samples)},
      ),
      finish: (id) =>
          QlipSdk.finishInferStream(modelName: _whisperModel, streamId: id),
      cancel: (id) =>
          QlipSdk.cancelInferStream(streamId: id, modelName: _whisperModel),
    )..add(seed);
    session.onText = (text) {
      if (!textWhileCurrentOnly || identical(_session, session)) {
        onText(text);
      }
    };
    _session = session;
    final generation = ++_generation;
    unawaited(_openWhenReady(session, generation, onUnavailable));
    _pumpTimer = Timer.periodic(
      const Duration(milliseconds: PipelineConfig.speculativeIntervalMs),
      (_) => _pumpTick(session, onUnavailable),
    );
  }

  /// Queue new capture audio. Near-real-time feed: the SDK only sees a pause
  /// once the audio reaches it, so its pause partial — the text at COMMIT —
  /// waits on this pump.
  void onSamples(List<double> samples) {
    final session = _session;
    if (session == null) {
      return;
    }
    session.add(samples);
    if (session.isOpen && session.pendingSamples >= _pumpSamples) {
      unawaited(session.pump());
    }
  }

  /// Speech paused: push the pause audio now so the SDK can close the segment
  /// (or force its pause partial) before COMMIT asks for the text.
  void onPause() {
    final session = _session;
    if (session != null) {
      unawaited(session.pump());
    }
  }

  /// The running text, only when it is known to cover the speech end at
  /// [speechEndSamples] plus [tailSamples] — i.e. when judging its last word
  /// is judging the last word the user said. `null` when the text may still be behind
  /// the audio: a stale partial ("fly to" while "Paris" is still in flight)
  /// must never hold a finished turn.
  String? coveringText({
    required int speechEndSamples,
    required int tailSamples,
  }) {
    final session = _session;
    if (session == null || !session.isOpen) {
      return null;
    }
    if (session.coveredSamples < speechEndSamples + tailSamples) {
      return null;
    }
    final text = session.text;
    return text.isEmpty ? null : text;
  }

  /// Detach the live stream; the caller finishes or cancels it.
  WhisperStreamSession? take() {
    _generation++;
    _pumpTimer?.cancel();
    _pumpTimer = null;
    final session = _session;
    _session = null;
    return session;
  }

  /// Abandon the live stream.
  void cancel() {
    take()?.cancel();
  }

  Future<void> _openWhenReady(
    WhisperStreamSession session,
    int generation,
    void Function(String reason) onUnavailable,
  ) async {
    var ready = false;
    try {
      ready = await _ensureWhisperReady();
    } catch (e) {
      _log.warning('[STT] Whisper stream readiness check failed: $e');
    }
    if (!_isMounted() ||
        generation != _generation ||
        !identical(_session, session)) {
      return;
    }
    if (!ready) {
      onUnavailable('whisper not ready');
      return;
    }
    session.open(
      WhisperStreamSession.options(
        language: _language(),
        vadModelName: ModelConstants.vadModelName,
        partialIntervalMs: PipelineConfig.whisperStreamPartialIntervalMs,
        pausePartialMs: PipelineConfig.whisperStreamPausePartialMs,
        minPartialSpeechMs: PipelineConfig.whisperStreamMinPartialSpeechMs,
      ),
    );
    _log.info('[STT] Whisper stream open (${session.streamId})');
    unawaited(session.pump());
  }

  void _pumpTick(
    WhisperStreamSession session,
    void Function(String reason) onUnavailable,
  ) {
    if (!identical(_session, session)) {
      return;
    }
    if (session.failed) {
      onUnavailable('${session.error}');
      return;
    }
    unawaited(session.pump());
  }
}
