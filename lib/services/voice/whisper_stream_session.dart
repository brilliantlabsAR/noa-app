import 'dart:async';

import 'package:noa/services/voice/stt/assistant_name_fix.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// Opens the SDK stream; the returned stream emits `infer_stream` chunks.
/// [onStarted] fires once the native session exists — appends sent before it
/// fail with `unknown whisper stream_id`.
typedef WhisperStreamOpenFn = Stream<Map<String, dynamic>> Function(
  String streamId,
  Map<String, dynamic> options,
  void Function() onStarted,
);

/// Pushes new PCM; completes once the SDK has processed it (paces capture).
typedef WhisperStreamAppendFn = Future<void> Function(
  String streamId,
  List<double> samples,
);

/// `finish` / `cancel` for one stream id.
typedef WhisperStreamControlFn = Future<void> Function(String streamId);

/// Outcome of [WhisperStreamSession.finish]. [failed] means the caller must
/// run whole-clip Whisper; [timedOut] means [text] is the running text
/// (committed segments + last partial) the SDK never finalized.
typedef WhisperStreamResult = ({String? text, bool failed, bool timedOut});

/// One live Whisper `infer_stream` per user clip — TheStage AppleSDK eaaa928
/// and AndroidSDK 059e078, same interface (`whisper_streaming.md`, example
/// app `Transcriber`).
///
/// Only new audio crosses the bridge. The SDK segments on its own VAD,
/// transcribes every closed segment once (`committed`) and the open tail on a
/// cadence (`partial`); [finish] flushes the tail and returns the final text,
/// so COMMIT→text no longer grows with the clip (433 → 4 ms p50 on the SDK
/// long-monologue corpus).
///
/// Appends are serial: one in flight, newer audio coalesced into the next
/// round. Any SDK error marks the session [failed]; the caller still holds
/// the full capture and falls back to whole-clip Whisper.
class WhisperStreamSession {
  WhisperStreamSession({
    required this.streamId,
    required WhisperStreamOpenFn open,
    required WhisperStreamAppendFn append,
    required WhisperStreamControlFn finish,
    required WhisperStreamControlFn cancel,
  }) : _open = open,
       _append = append,
       _finish = finish,
       _cancel = cancel;

  /// Full on-device only (iOS and Android): hybrid has no local Whisper.
  static bool shouldStream({
    required bool enabled,
    required VoiceSessionMode mode,
  }) {
    return enabled && mode == VoiceSessionMode.fullOnDevice;
  }

  /// `infer_stream` payload options (SDK names, ms).
  ///
  /// [vadModelName] is the name the app started Silero under. Android
  /// segments the stream on that model's bundle and refuses the stream
  /// without it; Apple ships the VAD inside the Whisper bundle and ignores
  /// the key (AndroidSDK 059e078 `whisper_streaming.md`).
  static Map<String, dynamic> options({
    required String language,
    required String vadModelName,
    required int partialIntervalMs,
    required int pausePartialMs,
    required int minPartialSpeechMs,
  }) {
    return {
      'language': language,
      'vad_model_name': vadModelName,
      'partial_interval_ms': partialIntervalMs,
      'pause_partial_ms': pausePartialMs,
      'min_partial_speech_ms': minPartialSpeechMs,
      'emit_partials': true,
    };
  }

  final String streamId;
  final WhisperStreamOpenFn _open;
  final WhisperStreamAppendFn _append;
  final WhisperStreamControlFn _finish;
  final WhisperStreamControlFn _cancel;

  /// Committed segments + live partial, whenever either changes.
  void Function(String text)? onText;

  final List<double> _pending = [];
  StreamSubscription<Map<String, dynamic>>? _sub;
  Completer<String>? _final;
  Future<void>? _drain;
  bool _opened = false;

  /// The native session exists; until then audio only queues.
  bool _started = false;
  Completer<void>? _startedGate;
  bool _failed = false;
  bool _closed = false;
  String _committed = '';
  String _partial = '';
  int _sentSamples = 0;

  /// Samples the running [text] is known to cover: the audio sent up to the
  /// append that produced the latest chunk. A partial transcribes the whole
  /// open segment and a commit closes it at the last voiced frame, so either
  /// covers every voiced sample sent so far.
  int _coveredSamples = 0;
  Object? _error;

  bool get isOpen => _opened && !_failed && !_closed;

  bool get failed => _failed;

  Object? get error => _error;

  /// Chunk counts by kind (diagnostics: are partials arriving live?).
  int partialChunks = 0;
  int committedChunks = 0;
  int otherChunks = 0;

  /// Samples the SDK has acknowledged.
  int get sentSamples => _sentSamples;

  /// Samples the running [text] covers (see [_coveredSamples]).
  int get coveredSamples => _coveredSamples;

  /// Samples queued but not yet handed to the SDK.
  int get pendingSamples => _pending.length;

  /// Closed segments only (no live partial), without the name fix.
  String get committedText => _committed;

  /// The open tail being re-transcribed.
  String get partialText => _partial;

  /// Best current text: committed segments plus the live partial.
  String get text => AssistantNameFix.apply(_join(_committed, _partial));

  /// Queue PCM. Safe before [open] (the prefill waits for Whisper to load).
  void add(List<double> samples) {
    if (_closed || _failed || samples.isEmpty) {
      return;
    }
    _pending.addAll(samples);
  }

  void open(Map<String, dynamic> options) {
    if (_opened || _closed) {
      return;
    }
    _opened = true;
    final started = Completer<void>();
    _startedGate = started;
    final done = Completer<String>();
    // Errors reach finish() when it awaits; never an unhandled zone error.
    done.future.ignore();
    _final = done;
    _sub =
        _open(streamId, options, () {
          if (_started || _closed) {
            return;
          }
          _started = true;
          started.complete();
          unawaited(pump());
        }).listen(
          _onChunk,
          onError: (Object e) {
            _markFailed(e);
          },
          onDone: () {
            if (!done.isCompleted) {
              done.complete(_committed);
            }
          },
        );
  }

  void _onChunk(Map<String, dynamic> chunk) {
    final kind = chunk['kind']?.toString() ?? '';
    final delta = (chunk['delta']?.toString() ?? '').trim();
    switch (kind) {
      case 'committed':
        committedChunks++;
        _committed = _join(_committed, delta);
        _partial = '';
        _coveredSamples = _sentSamples;
        onText?.call(text);
      case 'partial':
        partialChunks++;
        _partial = delta;
        _coveredSamples = _sentSamples;
        onText?.call(text);
      case 'final':
        _partial = '';
        _completeFinal(delta);
      case 'cancelled':
        _completeFinal(_committed);
      default:
        otherChunks++;
    }
  }

  /// Send whatever the SDK has not seen yet. Single-flight: a call arriving
  /// mid-append returns the running drain, which picks the new audio up.
  Future<void> pump() {
    final running = _drain;
    if (running != null) {
      return running;
    }
    if (!isOpen || !_started || _pending.isEmpty) {
      return Future<void>.value();
    }
    final drain = _drainPending();
    _drain = drain;
    unawaited(
      drain.whenComplete(() {
        if (identical(_drain, drain)) {
          _drain = null;
        }
      }),
    );
    return drain;
  }

  Future<void> _drainPending() async {
    while (isOpen && _pending.isNotEmpty) {
      final slice = List<double>.of(_pending);
      _pending.clear();
      try {
        await _append(streamId, slice);
        _sentSamples += slice.length;
      } catch (e) {
        _markFailed(e);
      }
    }
  }

  /// End of clip: push the remainder, finish, and return the SDK's final text
  /// within [timeout] (one budget for flush + final).
  Future<WhisperStreamResult> finish({required Duration timeout}) async {
    if (!isOpen) {
      _close(cancelNative: _opened);
      return (text: null, failed: true, timedOut: false);
    }
    final stopwatch = Stopwatch()..start();
    Duration remaining() {
      final left = timeout - stopwatch.elapsed;
      return left.isNegative ? Duration.zero : left;
    }

    try {
      // Audio queued before the native session existed goes out first.
      final gate = _startedGate;
      if (!_started && gate != null) {
        await gate.future.timeout(remaining());
      }
      // Wait out an in-flight append, then send what queued behind it.
      await pump().timeout(remaining());
      await pump().timeout(remaining());
      final done = _final;
      if (_failed || done == null) {
        _close(cancelNative: true);
        return (text: null, failed: true, timedOut: false);
      }
      await _finish(streamId).timeout(remaining());
      final finalText = await done.future.timeout(remaining());
      _close(cancelNative: false);
      return (text: _nonEmpty(finalText), failed: false, timedOut: false);
    } on TimeoutException {
      // The live partial is the user's latest words; committed alone drops
      // the tail the SDK never flushed.
      final running = text;
      _close(cancelNative: true);
      return (text: _nonEmpty(running), failed: false, timedOut: true);
    } catch (e) {
      _markFailed(e);
      _close(cancelNative: true);
      return (text: null, failed: true, timedOut: false);
    }
  }

  /// Abandon the clip (turn cancelled, superseded, or fell back).
  void cancel() {
    _close(cancelNative: _opened);
  }

  void _close({required bool cancelNative}) {
    if (_closed) {
      return;
    }
    _closed = true;
    _pending.clear();
    final sub = _sub;
    _sub = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    if (cancelNative) {
      unawaited(_cancel(streamId).catchError((Object _) {}));
    }
  }

  void _markFailed(Object e) {
    if (_failed) {
      return;
    }
    _failed = true;
    _error = e;
    _pending.clear();
    final done = _final;
    if (done != null && !done.isCompleted) {
      done.completeError(e);
    }
  }

  void _completeFinal(String value) {
    final done = _final;
    if (done != null && !done.isCompleted) {
      done.complete(value);
    }
  }

  static String _join(String a, String b) {
    final left = a.trim();
    final right = b.trim();
    if (left.isEmpty) {
      return right;
    }
    if (right.isEmpty) {
      return left;
    }
    return '$left $right';
  }

  /// The text [finish] hands back: the SDK's own final text does not pass
  /// through [text], so the name fix is applied here as well.
  static String? _nonEmpty(String text) {
    final t = text.trim();
    return t.isEmpty ? null : AssistantNameFix.apply(t);
  }
}
