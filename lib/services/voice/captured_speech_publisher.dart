import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/features/speaker_segmentation/services/session_speaker_labels.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_coordinator.dart';
import 'package:noa/services/voice/notes/live_note_preview.dart';
import 'package:noa/services/voice/notes/nemotron_note_clip.dart';
import 'package:noa/services/voice/notes/nemotron_note_live.dart';
import 'package:noa/services/voice/notes/nemotron_note_pipeline.dart';
import 'package:noa/services/voice/user_captured_speech_payload.dart';

final _log = Logger('CapturedSpeechPublisher');

/// Publishes capturing-mode on-device transcripts to `user_captured_speech`.
///
/// Speaker split with Nemotron (iOS + Android): a live stream per note
/// ([NemotronNoteLive]); otherwise each finished clip offline
/// ([NemotronNoteClip]); otherwise plain text.
///
/// Never sends `lk.chat` / `sendChatText`. Conversing must not call this.
class CapturedSpeechPublisher {
  CapturedSpeechPublisher(this._ref);

  final Ref _ref;
  final SessionSpeakerLabels _labels = SessionSpeakerLabels();

  late final NemotronNotePipeline _nemotron = NemotronNotePipeline(
    _ref,
    nextOtherId: _labels.nextOther,
  );
  late final NemotronNoteClip _nemotronClip = NemotronNoteClip(_ref, _nemotron);
  late final NemotronNoteLive _nemotronLive = NemotronNoteLive(
    _ref,
    _nemotron,
    onTurns: _publishLiveTurns,
    onUnsentAudio: _publishUnsentLiveAudio,
    onEmptyTurn: _rescueEmptyLiveTurn,
    onClosed: () => _preview.stop(),
    takeLiveText: () => _preview.takeText(),
  );

  /// Words as they are spoken, beside the live stream (display only).
  late final LiveNotePreview _preview = LiveNotePreview(_ref);

  /// GLiNEREL per note line (`glinerel-v1`): the line goes at once with an
  /// ID, its tags follow in a `user_nlp` batch (Immediate or Later).
  late final CapturedSpeechNlpCoordinator _nlp = CapturedSpeechNlpCoordinator(
    _ref,
    transmit: (line, nlp) => _transmit(
      PendingNoteLine(
        text: line.text,
        captureTimestamp: line.captureTimestamp,
        device: line.device,
        speaker: line.speaker,
        nlp: nlp,
      ),
    ),
  );

  /// Wall clock of the live note's first sample.
  DateTime _liveNoteStartedAt = DateTime.now();
  String _liveNoteDevice = 'halo';

  /// Note lines LiveKit could not take (room down / rejoining). Sent, in
  /// order, by [flushPending] after the next join; survives [resetSession]
  /// because a rejoin resets the session but the notes are still owed.
  final PendingNoteLines _pending = PendingNoteLines();
  bool _flushing = false;

  /// Session over (room teardown): forget the other voices and their
  /// `spk_N`. Not called on a soft rejoin — the same people are still in
  /// the room, and a reset there renumbered them mid-session.
  void resetSession() {
    _labels.reset();
    unawaited(_resetNemotron());
  }

  Future<void> _resetNemotron() async {
    await _nemotronLive.cancel('session_reset', includeFinishing: true);
    _nemotron.resetVoices();
    await _nemotron.release(reason: 'session_reset', force: true);
  }

  /// Provider disposed: nothing may keep streaming.
  void dispose() {
    unawaited(_nemotronLive.cancel('disposed', includeFinishing: true));
    _nlp.dispose();
  }

  /// Logout: lines LiveKit has not taken yet belong to the user who left;
  /// the next user must never send them.
  void clearPendingForLogout() {
    if (_pending.isNotEmpty) {
      _log.info(
        '[CapturedSpeech] logout — dropped ${_pending.length} unsent lines',
      );
    }
    _pending.clear();
  }

  /// GLiNEREL: sends tags (and lines an older build held) left on disk by an
  /// earlier run (app killed).
  void startNlp() {
    unawaited(_nlp.start());
  }

  // ── Live note ──────────────────────────────────────────

  /// The note's audio goes to [addLiveNoteSamples] (not per-clip capture)
  /// while true.
  bool get isLiveNoteActive => _nemotronLive.isActive;

  /// Note opened. True → this note streams live; false → per-clip capture.
  bool beginLiveNote() {
    final started = _nemotronLive.begin();
    if (started) {
      _liveNoteStartedAt = DateTime.now();
      _liveNoteDevice = _device();
      _preview.start();
    }
    return started;
  }

  void addLiveNoteSamples(List<double> samples) {
    _nemotronLive.addSamples(samples);
    _preview.onSamples(samples);
  }

  /// Note closed: the last utterance is transcribed and published.
  Future<void> finishLiveNote({required bool mirrorToChat}) {
    return _nemotronLive.finish(mirrorToChat: mirrorToChat);
  }

  Future<void> cancelLiveNote(String reason) {
    return _nemotronLive.cancel(reason);
  }

  /// A note ended: if Nemotron failed to load, retry it in the background.
  void retryNotesModelIfFailed() => _nemotron.retryLoadIfFailed();

  Future<void> _publishLiveTurns(
    List<LiveNoteTurn> turns,
    bool mirrorToChat,
  ) async {
    // The preview row of this utterance: the first turn replaces it, later
    // turns of the same utterance follow it, and a new row starts now.
    final liveId = _preview.commit();
    if (liveId != null && !mirrorToChat) {
      _endLiveRow(liveId);
    }
    for (final turn in turns) {
      if (kDebugMode) {
        _log.info(
          '[STT] [Capturing] [NOTE_LIVE] (${turn.speaker}): "${turn.text}"',
        );
      }
      await _send(
        text: turn.text,
        captureTimestamp: _liveNoteStartedAt.add(turn.offset),
        device: _liveNoteDevice,
        speaker: turn.speaker,
        liveId: mirrorToChat ? liveId : null,
        mirrorToChat: mirrorToChat,
      );
    }
  }

  /// A turn the SDK reported with speech but no text: Whisper on that slice,
  /// published under the turn's own label. Whatever the cause, the words are
  /// not dropped.
  Future<void> _rescueEmptyLiveTurn(
    List<double> pcm,
    Duration offset,
    String? speaker,
    bool mirrorToChat,
  ) async {
    final seconds = (pcm.length / 16000).toStringAsFixed(1);
    var text = '';
    try {
      text =
          (await _ref.read(sttAudioServiceProvider.notifier).transcribePcm(pcm))
              ?.trim() ??
          '';
    } catch (e) {
      _log.warning('[NOTE_LIVE] rescue ${seconds}s ($speaker) failed: $e');
      return;
    }
    if (text.isEmpty) {
      _log.info(
        '[NOTE_LIVE] rescue ${seconds}s ($speaker): Whisper found no words',
      );
      return;
    }
    _log.info(
      '[NOTE_LIVE] rescued ${seconds}s ($speaker): ${text.length} chars',
    );
    if (kDebugMode) {
      _log.info('[STT] [Capturing] [NOTE_LIVE] ($speaker) rescued: "$text"');
    }
    await _send(
      text: text,
      captureTimestamp: _liveNoteStartedAt.add(offset),
      device: _liveNoteDevice,
      speaker: speaker,
      liveId: null,
      mirrorToChat: mirrorToChat,
    );
  }

  /// The stream failed: audio it never committed still becomes a note.
  /// With Nemotron ready it goes through the offline clip split (speakers
  /// kept); otherwise plain Whisper, one line (dropped with a log if that
  /// is not ready either).
  void _publishUnsentLiveAudio(
    List<double> pcm,
    Duration offset,
    bool mirrorToChat,
  ) {
    final capturedAt = _liveNoteStartedAt.add(offset);
    final device = _liveNoteDevice;
    unawaited(() async {
      try {
        if (_nemotron.componentsNotReady() == null) {
          final sent = await _publishNemotronClip(
            pcm: pcm,
            text: '',
            capturedAt: capturedAt,
            device: device,
            liveId: null,
            mirrorToChat: mirrorToChat,
          );
          if (sent) {
            return;
          }
        }
        final text =
            (await _ref
                    .read(sttAudioServiceProvider.notifier)
                    .transcribePcm(pcm))
                ?.trim() ??
            '';
        if (text.isEmpty) {
          _log.info(
            '[NOTE_LIVE] unsent ${(pcm.length / 16000).toStringAsFixed(1)}s '
            'gave no text — dropped',
          );
          return;
        }
        await _send(
          text: text,
          captureTimestamp: capturedAt,
          device: device,
          speaker: null,
          liveId: null,
          mirrorToChat: mirrorToChat,
        );
      } catch (e) {
        _log.warning('[NOTE_LIVE] unsent audio publish failed: $e');
      }
    }());
  }

  // ── Per-clip capture (offline split) ─────────────────

  /// [liveId] is the clip's live transcript row (Whisper stream); the first
  /// committed turn replaces it, and it is dropped if nothing is published.
  /// [mirrorToChat] false keeps the turns out of the chat overlay (a note
  /// closed by conversing: the conversation owns the chat by then).
  Future<void> publishClip({
    required List<double> pcm,
    required String? fullText,
    DateTime? captureTimestamp,
    String? liveId,
    bool mirrorToChat = true,
  }) async {
    try {
      await _publishClip(
        pcm: pcm,
        fullText: fullText,
        captureTimestamp: captureTimestamp,
        liveId: liveId,
        mirrorToChat: mirrorToChat,
      );
    } finally {
      if (liveId != null) {
        _endLiveRow(liveId);
      }
    }
  }

  Future<void> _publishClip({
    required List<double> pcm,
    required String? fullText,
    required DateTime? captureTimestamp,
    required String? liveId,
    required bool mirrorToChat,
  }) async {
    final text = fullText?.trim() ?? '';
    if (pcm.isEmpty && text.isEmpty) {
      return;
    }

    final capturedAt = captureTimestamp ?? DateTime.now();
    final device = _device();

    if (pcm.length < PipelineConfig.minSamplesForInfer) {
      if (text.isEmpty) {
        return;
      }
      await _send(
        text: text,
        captureTimestamp: capturedAt,
        device: device,
        speaker: null,
        liveId: liveId,
        mirrorToChat: mirrorToChat,
      );
      return;
    }

    await _publishNemotronClip(
      pcm: pcm,
      text: text,
      capturedAt: capturedAt,
      device: device,
      liveId: liveId,
      mirrorToChat: mirrorToChat,
    );
  }

  /// Nemotron offline on the finished clip. No split → the clip's text.
  /// False when nothing was sent (no split and no text).
  Future<bool> _publishNemotronClip({
    required List<double> pcm,
    required String text,
    required DateTime capturedAt,
    required String device,
    required String? liveId,
    required bool mirrorToChat,
  }) async {
    final lines = await _nemotronClip.run(pcm);
    if (lines != null && lines.length > 1) {
      for (final line in lines) {
        if (line.text.isEmpty) {
          continue;
        }
        final speaker = _wireSpeakerFor(line);
        if (kDebugMode) {
          _log.info('[STT] [Capturing] [MULTISPK] ($speaker): "${line.text}"');
        }
        final startMs = (line.turn.interval.startSec * 1000).round();
        await _send(
          text: line.text,
          captureTimestamp: capturedAt.add(Duration(milliseconds: startMs)),
          device: device,
          speaker: speaker,
          liveId: liveId,
          mirrorToChat: mirrorToChat,
        );
      }
      return true;
    }
    // One speaker (or no split): one message, the clip's full text.
    final solo = text.isNotEmpty
        ? text
        : (lines == null || lines.isEmpty ? '' : lines.first.text);
    if (solo.isEmpty) {
      return false;
    }
    final speaker = lines == null || lines.isEmpty
        ? null
        : _wireSpeakerFor(lines.first);
    if (kDebugMode) {
      _log.info('[STT] [Capturing] [MULTISPK] ($speaker): "$solo"');
    }
    await _send(
      text: solo,
      captureTimestamp: capturedAt,
      device: device,
      speaker: speaker,
      liveId: liveId,
      mirrorToChat: mirrorToChat,
    );
    return true;
  }

  /// Other people use their session `spk_N` (stable across clips); the
  /// clip-local number would give one person a new N in every clip.
  String? _wireSpeakerFor(MultiSpeakerCaptureLine line) {
    if (line.turn.label == SpeakerTurnLabel.other) {
      return line.sessionSpeaker;
    }
    return _labels.wireSpeaker(line.turn);
  }

  String _device() =>
      _ref.read(glasslessModeNotifierProvider) ? 'phone' : 'halo';

  Future<void> _send({
    required String text,
    required DateTime captureTimestamp,
    required String device,
    required String? speaker,
    required String? liveId,
    required bool mirrorToChat,
  }) async {
    if (mirrorToChat) {
      _showTurnInChat(speaker: speaker, text: text, liveId: liveId);
    }
    // GLiNEREL on: the line goes now with an ID and `nlp_expected`; its tags
    // follow in a `user_nlp` batch (Immediate soon, Later when idle).
    final clientMessageId = await _nlp.queueTags(
      text: text,
      captureTimestamp: captureTimestamp,
      device: device,
      speaker: speaker,
    );
    final line = PendingNoteLine(
      text: text,
      captureTimestamp: captureTimestamp,
      device: device,
      speaker: speaker,
      clientMessageId: clientMessageId,
    );
    // Older lines still waiting go first: a new line joins the queue and
    // the flush sends everything in capture order.
    if (_pending.isNotEmpty) {
      _enqueue(line, reason: 'behind ${_pending.length} queued');
      await flushPending();
      return;
    }
    if (await _transmit(line)) {
      if (kDebugMode) {
        _log.info('[CapturedSpeech] LiveKit TX note ($speaker): "$text"');
      }
      return;
    }
    _enqueue(line, reason: 'LiveKit down');
  }

  void _enqueue(PendingNoteLine line, {required String reason}) {
    final dropped = _pending.add(line);
    if (dropped != null) {
      _log.warning(
        '[CapturedSpeech] note queue full — dropped oldest line '
        '("${dropped.text}")',
      );
    }
    _log.warning(
      '[CapturedSpeech] $reason — note line queued '
      '(${_pending.length} pending) (${line.speaker}): "${line.text}"',
    );
  }

  /// Sends the lines queued while LiveKit was down, oldest first. Stops at
  /// the first line that still cannot go out (it stays queued). Called by
  /// the room manager once the room is ready again.
  Future<void> flushPending() async {
    // Room back: Later-mode lines held on disk resume too (load is once).
    startNlp();
    if (_flushing || _pending.isEmpty) {
      return;
    }
    _flushing = true;
    var sent = 0;
    try {
      while (_pending.isNotEmpty) {
        final line = _pending.first;
        if (!await _transmit(line)) {
          break;
        }
        _pending.removeFirst();
        sent += 1;
      }
    } finally {
      _flushing = false;
    }
    _log.info(
      '[CapturedSpeech] note queue flushed: sent=$sent '
      'still pending=${_pending.length}',
    );
  }

  /// One LiveKit text-stream send; false = not delivered (logged by LK).
  Future<bool> _transmit(PendingNoteLine line) async {
    final payload = UserCapturedSpeechPayload.record(
      text: line.text,
      captureTimestamp: line.captureTimestamp,
      uploadTimestamp: DateTime.now(),
      device: line.device,
      speaker: line.speaker,
      nlp: line.nlp,
      clientMessageId: line.clientMessageId,
    );
    try {
      return await _ref
          .read(liveKitControllerProvider.notifier)
          .sendTextStream(
            topic: LiveKitConfig.userCapturedSpeechTopic,
            text: jsonEncode(payload),
          );
    } catch (e, st) {
      _log.warning('[CapturedSpeech] publish failed: $e', e, st);
      return false;
    }
  }
}

/// A note line waiting for LiveKit; `uploadTimestamp` is set at send time.
@immutable
class PendingNoteLine {
  const PendingNoteLine({
    required this.text,
    required this.captureTimestamp,
    required this.device,
    required this.speaker,
    this.nlp,
    this.clientMessageId,
  });

  final String text;
  final DateTime captureTimestamp;
  final String device;
  final String? speaker;

  /// `glinerel-v1` block for [text], or null. Only a line an older build
  /// held itself carries one; new lines get theirs in a `user_nlp` batch.
  final Map<String, dynamic>? nlp;

  /// GLiNEREL on: the ID its later `user_nlp` tags name (sent with
  /// `nlp_expected: true`).
  final String? clientMessageId;
}

/// FIFO of [PendingNoteLine]s capped at [cap]; adding past the cap drops the
/// oldest line so a long outage cannot grow the queue without bound.
class PendingNoteLines {
  PendingNoteLines({this.cap = 64});

  final int cap;
  final List<PendingNoteLine> _lines = [];

  int get length => _lines.length;
  bool get isEmpty => _lines.isEmpty;
  bool get isNotEmpty => _lines.isNotEmpty;
  PendingNoteLine get first => _lines.first;

  /// Returns the line dropped to make room, if any.
  PendingNoteLine? add(PendingNoteLine line) {
    PendingNoteLine? dropped;
    if (_lines.length >= cap) {
      dropped = _lines.removeAt(0);
    }
    _lines.add(line);
    return dropped;
  }

  void removeFirst() {
    _lines.removeAt(0);
  }

  void clear() {
    _lines.clear();
  }
}

extension on CapturedSpeechPublisher {
  /// fullOnDevice only: mirror the committed turn into the chat overlay with
  /// its speaker name. Cleared again on the next note/conversing transition.
  void _showTurnInChat({
    required String? speaker,
    required String text,
    required String? liveId,
  }) {
    if (!VasCapability.isOnDeviceSpeechSupported()) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .addCapturedSpeechTurn(
            speakerName: UserCapturedSpeechPayload.speakerDisplayName(speaker),
            text: text,
            liveId: liveId,
          );
    } catch (e) {
      _log.fine('[CapturedSpeech] chat mirror failed: $e');
    }
  }

  void _endLiveRow(String liveId) {
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .endCapturedSpeechLive(liveId);
    } catch (e) {
      _log.fine('[CapturedSpeech] live row cleanup failed: $e');
    }
  }
}

final capturedSpeechPublisherProvider = Provider<CapturedSpeechPublisher>((
  ref,
) {
  final publisher = CapturedSpeechPublisher(ref);
  ref.onDispose(publisher.dispose);
  publisher.startNlp();
  return publisher;
});
