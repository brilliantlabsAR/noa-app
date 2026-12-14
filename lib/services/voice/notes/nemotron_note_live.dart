import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/services/vision_language_service.dart';
import 'package:noa/services/voice/notes/nemotron_note_pipeline.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('NemotronNoteLive');

/// One committed turn of a live note, ready to publish.
@immutable
class LiveNoteTurn {
  const LiveNoteTurn({
    required this.text,
    required this.offset,
    required this.speaker,
  });

  final String text;

  /// From the start of the note (= the stream's first sample).
  final Duration offset;

  /// Wire speaker: `user`, a session `spk_N`, or null (unknown).
  final String? speaker;
}

enum _LiveState { idle, opening, open, finishing }

/// Live mode: the whole memory note streams into one
/// `nemotron-multispeaker` stream — the SDK example's live flow.
///
/// Audio goes in as ~100 ms appends, chained so the SDK sees them in order.
/// The pipeline's own VAD commits an utterance on its pause and transcribes
/// each turn; Nemotron keeps one speaker cache for the whole note, and
/// `identity_update` merges re-point the naming of later turns. Turns are
/// published as they commit, so a relabel never rewrites a line already sent.
///
/// Anything that stops the stream (open failure, append error, stream error,
/// cancel) returns to [_LiveState.idle]; [isActive] turns false and the VAS
/// note path falls back to per-clip capture from the next speech onset.
class NemotronNoteLive {
  NemotronNoteLive(
    this._ref,
    this._pipeline, {
    required Future<void> Function(List<LiveNoteTurn> turns, bool mirrorToChat)
    onTurns,
    required void Function(List<double> pcm, Duration offset, bool mirrorToChat)
    onUnsentAudio,
    required Future<void> Function(
      List<double> pcm,
      Duration offset,
      String? speaker,
      bool mirrorToChat,
    )
    onEmptyTurn,
    required void Function() onClosed,
    required String? Function() takeLiveText,
  }) : _onTurns = onTurns,
       _onUnsentAudio = onUnsentAudio,
       _onEmptyTurn = onEmptyTurn,
       _onClosed = onClosed,
       _takeLiveText = takeLiveText;

  final Ref _ref;
  final NemotronNotePipeline _pipeline;
  final Future<void> Function(List<LiveNoteTurn> turns, bool mirrorToChat)
  _onTurns;

  /// Audio the stream never turned into turns (it failed) — sent unsplit.
  final void Function(List<double> pcm, Duration offset, bool mirrorToChat)
  _onUnsentAudio;

  /// A turn the SDK reported with speech but no text: its audio, for the
  /// caller to transcribe and publish under the turn's label.
  final Future<void> Function(
    List<double> pcm,
    Duration offset,
    String? speaker,
    bool mirrorToChat,
  )
  _onEmptyTurn;

  /// Stream back to idle (finished, failed or cancelled).
  final void Function() _onClosed;

  /// The live preview row's text (what the chat showed while the person
  /// spoke), once per row; null when there is none.
  final String? Function() _takeLiveText;

  static const int _sampleRate = 16000;

  /// Least speech in a text-less turn worth a Whisper pass of its own;
  /// shorter ones are the SDK's own min_turn_asr skips (and hallucinate).
  static const double _rescueMinSpeechSec = 1.0;

  /// ~100 ms per append (the SDK example's size).
  static const int _appendSamples = _sampleRate ~/ 10;

  /// Audio held while the stream opens; past this the note falls back.
  static const int _maxOpeningSamples = _sampleRate * 30;

  /// Uncommitted audio kept for a failure mid-note (the SDK's longest
  /// utterance is 27 s).
  static const int _maxUncommittedSamples = _sampleRate * 30;

  /// Longest wait for `final` after finishing (last utterance's ASR).
  static const Duration _finalTimeout = Duration(seconds: 30);

  static const String _visionHoldReason = 'note_live_stream';

  _LiveState _state = _LiveState.idle;

  /// Bumped by every start and stop; async work from an older stream checks
  /// it and drops its result.
  int _generation = 0;

  String? _streamId;
  StreamSubscription<NemotronStreamEvent>? _events;
  Future<void> _appendChain = Future.value();
  Future<void> _publishChain = Future.value();
  Future<void>? _opening;
  Completer<void>? _final;

  final List<double> _openingBuffer = [];
  final List<double> _pending = [];

  /// Audio sent since the last committed utterance — rescued (unsplit) if
  /// the stream fails before committing it. Keeps the newest
  /// [_maxUncommittedSamples].
  final _SampleRing _uncommitted = _SampleRing(_maxUncommittedSamples);

  /// Samples appended so far (stream time of the next append).
  int _sentSamples = 0;

  /// Wall clock since `begin()`; compared with fed audio in the utterance log
  /// to show whether the glasses delivered every sample.
  final Stopwatch _wall = Stopwatch();

  NoteIdentity? _identity;
  final Map<String, String> _named = {};
  final Set<String> _asUser = {};
  bool _mirrorToChat = true;
  bool _visionHeld = false;
  int _utterances = 0;

  /// Publishes queued on [_publishChain] and not yet done.
  int _publishing = 0;

  /// The preview row also holds an earlier utterance: one published no
  /// labelled turn, so nothing committed (replaced) the row after it.
  bool _previewSpansEarlier = false;

  /// The note's audio goes here (not to per-clip capture) while true.
  bool get isActive =>
      _state == _LiveState.opening || _state == _LiveState.open;

  /// Note opened: starts a live stream when it can. Decided synchronously so
  /// the note's first audio already goes to the right place. False → this
  /// note uses per-clip capture.
  bool begin() {
    if (!UserPrefs().notesDiarizationLive) {
      return false;
    }
    if (_state != _LiveState.idle) {
      _log.info('[NOTE_LIVE] previous stream still ${_state.name} — clips');
      return false;
    }
    final notReady = _pipeline.componentsNotReady();
    if (notReady != null) {
      // Nemotron still loading (the session load's background start): open
      // anyway and wait for it in [_open]; the opening buffer holds the note
      // meanwhile. Only a missing speaker-id, or no load at all, means clips.
      if (!_pipeline.isSpeakerIdReady || !_pipeline.isNemotronLoadInFlight) {
        _log.info('[NOTE_LIVE] not started: $notReady — clips');
        return false;
      }
      _log.info('[NOTE_LIVE] $notReady — stream opens when the load lands');
    }
    final identity = _pipeline.noteIdentity();
    if (identity == null) {
      _log.info('[NOTE_LIVE] not started: no enrolled voiceprint — clips');
      return false;
    }
    _generation++;
    _state = _LiveState.opening;
    _identity = identity;
    _named.clear();
    _asUser.clear();
    _openingBuffer.clear();
    _pending.clear();
    _uncommitted.clear();
    _sentSamples = 0;
    _wall
      ..reset()
      ..start();
    _appendChain = Future.value();
    _publishChain = Future.value();
    _mirrorToChat = true;
    _utterances = 0;
    _publishing = 0;
    _previewSpansEarlier = false;
    _holdVision();
    // Guards the wiring from a clip-path release while this stream opens.
    _pipeline.liveStreamOpen = true;
    _opening = _open(_generation, identity);
    return true;
  }

  Future<void> _open(int generation, NoteIdentity identity) async {
    final watch = Stopwatch()..start();
    try {
      final whisperReady = await _ref
          .read(modelRegistryProvider.notifier)
          .ensureWhisperReadyForInference();
      if (generation != _generation) {
        return;
      }
      if (!whisperReady) {
        _fail(generation, 'whisper (encoder) not ready');
        return;
      }
      await _pipeline.waitForNemotronLoad();
      if (generation != _generation) {
        return;
      }
      final notReady = _pipeline.componentsNotReady();
      if (notReady != null) {
        _fail(generation, notReady);
        return;
      }
      if (!await _pipeline.ensureStarted(streamOpening: true)) {
        _fail(generation, 'pipeline start failed');
        return;
      }
      if (generation != _generation) {
        return;
      }
      final streamId = QlipSdk.newStreamId(
        NemotronNotePipeline.pipelineModelName,
      );
      final events = await QlipSdk.nemotronMultiSpeakerOpen(
        modelName: NemotronNotePipeline.pipelineModelName,
        streamId: streamId,
        settings: _pipeline.settingsFor(
          identity,
          known: _pipeline.knownVoices(identity),
          transcribe: true,
        ),
      );
      if (generation != _generation) {
        // Cancelled while opening: close the stream nobody will read (and
        // its channel subscription).
        unawaited(events.listen(null).cancel());
        unawaited(_cancelNative(streamId));
        return;
      }
      _streamId = streamId;
      _events = events.listen(
        (event) => _onEvent(generation, event),
        onError: (Object e) => _fail(generation, 'stream error: $e'),
        onDone: () => _completeFinal(generation),
      );
      _state = _LiveState.open;
      _log.info(
        '[NOTE_LIVE] stream open in ${watch.elapsedMilliseconds} ms '
        '(${(_openingBuffer.length / _sampleRate).toStringAsFixed(1)}s '
        'buffered)',
      );
      _pending.addAll(_openingBuffer);
      _openingBuffer.clear();
      _flush();
    } catch (e) {
      _fail(generation, 'open failed: $e');
    }
  }

  /// Mic audio (16 kHz mono) while the note is open.
  void addSamples(List<double> samples) {
    switch (_state) {
      case _LiveState.opening:
        _openingBuffer.addAll(samples);
        if (_openingBuffer.length > _maxOpeningSamples) {
          _fail(_generation, 'stream still opening after 30 s');
        }
      case _LiveState.open:
        _pending.addAll(samples);
        if (_pending.length >= _appendSamples) {
          _flush();
        }
      case _LiveState.idle:
      case _LiveState.finishing:
        break;
    }
  }

  void _flush() {
    final streamId = _streamId;
    if (streamId == null || _pending.isEmpty) {
      return;
    }
    final chunk = Float32List.fromList(_pending);
    _pending.clear();
    _uncommitted.addAll(chunk);
    _sentSamples += chunk.length;
    final generation = _generation;
    _appendChain = _appendChain.then((_) async {
      if (generation != _generation) {
        return;
      }
      try {
        await QlipSdk.nemotronMultiSpeakerAppend(
          modelName: NemotronNotePipeline.pipelineModelName,
          streamId: streamId,
          audio: chunk,
        );
      } catch (e) {
        _fail(generation, 'append failed: $e');
      }
    });
  }

  void _onEvent(int generation, NemotronStreamEvent event) {
    if (generation != _generation) {
      return;
    }
    switch (event.kind) {
      case 'utterance':
        _utterances++;
        _nameNewVoices(event.voices);
        // Stream sample of `_uncommitted[0]`; turn times are stream seconds.
        final bufferStart = _sentSamples - _uncommitted.length;
        final items = <_PublishItem>[];
        for (final t in event.turns) {
          final text = t.text.trim();
          final speaker = NemotronNotePipeline.wireSpeakerOf(t, _names);
          final offset = Duration(milliseconds: (t.start * 1000).round());
          if (text.isNotEmpty) {
            items.add(
              _PublishItem.turn(
                LiveNoteTurn(text: text, offset: offset, speaker: speaker),
              ),
            );
            continue;
          }
          final pcm = _rescueSlice(t, bufferStart);
          if (pcm != null) {
            items.add(_PublishItem.rescue(pcm, offset, speaker));
          }
        }
        _uncommitted.clear();
        _log.info(
          '[NOTE_LIVE] utterance #$_utterances: ${event.turns.length} turn(s) '
          '[${event.turns.map((t) => '${t.speaker}:${NemotronNotePipeline.wireSpeakerOf(t, _names) ?? '-'}').join(' ')}] '
          '${_stages(event.profile)} '
          'fed=${(_sentSamples / _sampleRate).toStringAsFixed(1)}s '
          'wall=${(_wall.elapsedMilliseconds / 1000).toStringAsFixed(1)}s',
        );
        // One line per turn: where it sat in the stream, how much speech it
        // held, whether the SDK transcribed it (min_turn_asr) and whether the
        // text came back empty — the cases the published lines hide.
        for (final t in event.turns) {
          _log.info(
            '[NOTE_LIVE]   turn ${t.speaker} '
            '${t.start.toStringAsFixed(1)}-${t.end.toStringAsFixed(1)}s '
            'speech=${t.audioSeconds.toStringAsFixed(1)}s '
            'transcribed=${t.transcribed} '
            'text=${t.text.trim().isEmpty ? '(empty)' : '${t.text.trim().length} chars'}',
          );
        }
        if (items.isEmpty && event.turns.isNotEmpty) {
          final item = _liveTextItem(event.turns);
          if (item != null) {
            items.add(item);
          }
        }
        // Only a labelled turn commits (replaces) the preview row; without
        // one the row runs on into the next utterance.
        _previewSpansEarlier = !items.any((i) => i.turn != null);
        if (items.isNotEmpty) {
          final mirror = _mirrorToChat;
          _publishing++;
          _publishChain = _publishChain.then(
            (_) => _publishItems(items, mirror)
                .catchError((Object e) {
                  _log.warning('[NOTE_LIVE] publish failed: $e');
                })
                .whenComplete(() {
                  if (generation == _generation) {
                    _publishing--;
                  }
                }),
          );
        }
      case 'identity_update':
        // A re-joined label takes the surviving one's name (sent lines keep
        // theirs — only later turns change).
        event.merges.forEach((from, to) {
          final name = _named.remove(from);
          if (name != null) {
            _named.putIfAbsent(to, () => name);
          }
          if (_asUser.remove(from)) {
            _asUser.add(to);
          }
        });
        _nameNewVoices(event.voices);
        _log.info(
          '[NOTE_LIVE] identity_update merges=${event.merges} '
          'voices=[${event.voices.map((v) => '${v.speaker}:${v.identity ?? '-'}').join(' ')}]',
        );
      case 'reset':
        _log.info('[NOTE_LIVE] speaker cache reset (${event.reason ?? '-'})');
      case 'final':
      case 'cancelled':
        _log.info(
          '[NOTE_LIVE] ${event.kind}: $_utterances utterance(s), '
          '${event.voices.length} speaker(s) ${_stages(event.profile)}',
        );
        _completeFinal(generation);
    }
  }

  ClipVoiceNames get _names => ClipVoiceNames(named: _named, asUser: _asUser);

  void _nameNewVoices(List<SpeakerVoice> voices) {
    final identity = _identity;
    if (identity == null) {
      return;
    }
    final names = _pipeline.nameVoices(
      voices,
      userVector: identity.user,
      userThreshold: identity.threshold,
      skip: {..._named.keys, ..._asUser},
    );
    _named.addAll(names.named);
    _asUser.addAll(names.asUser);
  }

  /// Note closed: sends the last audio, waits for the last utterance's turns
  /// and `final`, then closes. [mirrorToChat] false keeps late turns out of
  /// the chat (conversing already owns it).
  Future<void> finish({required bool mirrorToChat}) async {
    final opening = _opening;
    if (_state == _LiveState.opening && opening != null) {
      await opening;
    }
    if (_state != _LiveState.open) {
      return;
    }
    final generation = _generation;
    final streamId = _streamId!;
    _state = _LiveState.finishing;
    _mirrorToChat = mirrorToChat;
    _flush();
    final done = _final = Completer<void>();
    try {
      await _appendChain;
      if (generation == _generation) {
        await QlipSdk.finishInferStream(
          modelName: NemotronNotePipeline.pipelineModelName,
          streamId: streamId,
        );
        await done.future.timeout(_finalTimeout);
      }
    } on TimeoutException {
      _log.warning('[NOTE_LIVE] no final after ${_finalTimeout.inSeconds}s');
      unawaited(_cancelNative(streamId));
    } catch (e) {
      _log.warning('[NOTE_LIVE] finish failed: $e');
      unawaited(_cancelNative(streamId));
    }
    if (generation == _generation) {
      await _publishChain;
    }
    if (generation == _generation) {
      _teardown();
    }
  }

  /// Drops the stream now. A stream already finishing (note ended, last
  /// utterance on its way) is left to publish unless [includeFinishing]
  /// (session reset / dispose).
  Future<void> cancel(String reason, {bool includeFinishing = false}) async {
    if (_state == _LiveState.idle) {
      return;
    }
    if (_state == _LiveState.finishing && !includeFinishing) {
      _log.fine('[NOTE_LIVE] cancel ($reason) skipped — finishing');
      return;
    }
    _log.info('[NOTE_LIVE] cancel ($reason)');
    final streamId = _streamId;
    _teardown();
    if (streamId != null) {
      await _cancelNative(streamId);
    }
  }

  void _fail(int generation, String reason) {
    if (generation != _generation || _state == _LiveState.idle) {
      return;
    }
    _log.warning('[NOTE_LIVE] $reason — rest of the note uses clips');
    final unsent = [..._openingBuffer, ..._uncommitted.toList(), ..._pending];
    // Opening: the buffer starts the note. Open: the uncommitted audio
    // starts where it sits in the stream.
    final startSample = _openingBuffer.isNotEmpty
        ? 0
        : _sentSamples - _uncommitted.length;
    final offset = Duration(
      milliseconds: (startSample * 1000 / _sampleRate).round(),
    );
    final mirror = _mirrorToChat;
    final streamId = _streamId;
    _teardown();
    if (streamId != null) {
      unawaited(_cancelNative(streamId));
    }
    if (unsent.length >= _sampleRate ~/ 2) {
      _onUnsentAudio(unsent, offset, mirror);
    }
  }

  void _completeFinal(int generation) {
    if (generation != _generation) {
      return;
    }
    final done = _final;
    if (done != null && !done.isCompleted) {
      done.complete();
    }
  }

  /// Back to idle; any async work of this stream sees a new generation.
  void _teardown() {
    _generation++;
    _state = _LiveState.idle;
    _wall.stop();
    _streamId = null;
    _pipeline.liveStreamOpen = false;
    _opening = null;
    unawaited(_events?.cancel());
    _events = null;
    final done = _final;
    if (done != null && !done.isCompleted) {
      done.complete();
    }
    _final = null;
    _openingBuffer.clear();
    _pending.clear();
    _uncommitted.clear();
    _identity = null;
    _releaseVision();
    _onClosed();
  }

  Future<void> _cancelNative(String streamId) async {
    try {
      await QlipSdk.cancelInferStream(
        modelName: NemotronNotePipeline.pipelineModelName,
        streamId: streamId,
      );
    } catch (e) {
      _log.fine('[NOTE_LIVE] cancel stream failed: $e');
    }
  }

  /// Keeps a caption from unloading Whisper under the stream's ASR.
  void _holdVision() {
    if (_visionHeld) {
      return;
    }
    _visionHeld = true;
    try {
      _ref
          .read(visionLanguageServiceProvider.notifier)
          .beginVoiceHold(_visionHoldReason);
    } catch (e) {
      _log.fine('[NOTE_LIVE] vision hold failed: $e');
    }
  }

  void _releaseVision() {
    if (!_visionHeld) {
      return;
    }
    _visionHeld = false;
    try {
      _ref
          .read(visionLanguageServiceProvider.notifier)
          .endVoiceHold(_visionHoldReason);
    } catch (e) {
      _log.fine('[NOTE_LIVE] vision release failed: $e');
    }
  }

  /// Audio of a turn the SDK returned without text, when it held at least
  /// [_rescueMinSpeechSec] of speech and still sits in [_uncommitted].
  List<double>? _rescueSlice(SpeakerTurn t, int bufferStart) {
    if (t.audioSeconds < _rescueMinSpeechSec) {
      return null;
    }
    final lo = ((t.start * _sampleRate).round() - bufferStart).clamp(
      0,
      _uncommitted.length,
    );
    final hi = ((t.end * _sampleRate).round() - bufferStart).clamp(
      0,
      _uncommitted.length,
    );
    final span = '${t.start.toStringAsFixed(1)}-${t.end.toStringAsFixed(1)}s';
    if (hi - lo < _sampleRate * _rescueMinSpeechSec) {
      _log.warning(
        '[NOTE_LIVE] rescue ${t.speaker} $span skipped — audio no longer '
        'buffered (${((hi - lo) / _sampleRate).toStringAsFixed(1)}s left)',
      );
      return null;
    }
    _log.info(
      '[NOTE_LIVE] rescue ${t.speaker} $span: '
      '${((hi - lo) / _sampleRate).toStringAsFixed(1)}s to Whisper',
    );
    return _uncommitted.sublist(lo, hi);
  }

  /// An utterance whose every turn came back without text (and too short
  /// for [_rescueSlice]): the live preview's text for it — the words the chat
  /// showed — as one turn. Null unless the preview row holds only this
  /// utterance: nothing queued (a queued publish has not yet committed the
  /// previous row) and no earlier text-less utterance left in it.
  _PublishItem? _liveTextItem(List<SpeakerTurn> turns) {
    if (_publishing > 0 || _previewSpansEarlier) {
      return null;
    }
    final text = _takeLiveText();
    if (text == null) {
      return null;
    }
    final speakers = turns
        .map((t) => NemotronNotePipeline.wireSpeakerOf(t, _names))
        .toSet();
    final first = turns.first;
    _log.info(
      '[NOTE_LIVE] empty utterance #$_utterances — using live Whisper text '
      '(${text.length} chars)',
    );
    return _PublishItem.turn(
      LiveNoteTurn(
        text: text,
        offset: Duration(milliseconds: (first.start * 1000).round()),
        speaker: speakers.length == 1 ? speakers.first : null,
      ),
    );
  }

  /// Publishes an utterance in turn order: labelled turns in batches, and
  /// each text-less turn through [_onEmptyTurn] in its place.
  Future<void> _publishItems(List<_PublishItem> items, bool mirror) async {
    final batch = <LiveNoteTurn>[];
    Future<void> flush() async {
      if (batch.isEmpty) {
        return;
      }
      final turns = List<LiveNoteTurn>.of(batch);
      batch.clear();
      await _onTurns(turns, mirror);
    }

    for (final item in items) {
      final turn = item.turn;
      if (turn != null) {
        batch.add(turn);
        continue;
      }
      await flush();
      await _onEmptyTurn(item.pcm!, item.offset!, item.speaker, mirror);
    }
    await flush();
  }

  static String _stages(Map<String, double> profile) => profile.entries
      .where((e) => e.key.endsWith('_ms'))
      .map((e) => '${e.key}=${e.value.round()}')
      .join(' ');
}

/// Fixed-size buffer of the newest samples: appending past [capacity]
/// drops the oldest without shifting the rest.
class _SampleRing {
  _SampleRing(this.capacity) : _data = Float32List(capacity);

  final int capacity;
  final Float32List _data;

  /// Index of the oldest sample in [_data].
  int _start = 0;
  int _length = 0;

  int get length => _length;

  void clear() {
    _start = 0;
    _length = 0;
  }

  void addAll(Float32List samples) {
    var src = samples;
    if (src.length >= capacity) {
      src = Float32List.sublistView(src, src.length - capacity);
      _data.setAll(0, src);
      _start = 0;
      _length = capacity;
      return;
    }
    final overflow = _length + src.length - capacity;
    if (overflow > 0) {
      _start = (_start + overflow) % capacity;
      _length -= overflow;
    }
    final write = (_start + _length) % capacity;
    final firstPart = capacity - write < src.length
        ? capacity - write
        : src.length;
    _data.setRange(write, write + firstPart, src);
    if (firstPart < src.length) {
      _data.setRange(0, src.length - firstPart, src, firstPart);
    }
    _length += src.length;
  }

  /// Samples [lo, hi) counted from the oldest, as a new list.
  Float32List sublist(int lo, int hi) {
    final out = Float32List(hi - lo);
    for (var i = 0; i < out.length; i++) {
      out[i] = _data[(_start + lo + i) % capacity];
    }
    return out;
  }

  Float32List toList() => sublist(0, _length);
}

/// One entry of an utterance's publish order: a labelled turn, or the audio
/// of a turn that came back without text.
class _PublishItem {
  const _PublishItem.turn(this.turn)
    : pcm = null,
      offset = null,
      speaker = null;

  const _PublishItem.rescue(this.pcm, this.offset, this.speaker) : turn = null;

  final LiveNoteTurn? turn;
  final List<double>? pcm;
  final Duration? offset;
  final String? speaker;
}
