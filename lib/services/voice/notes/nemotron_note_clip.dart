import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/speaker_id_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/features/speaker_segmentation/models/labeled_speaker_turn.dart';
import 'package:noa/features/speaker_segmentation/models/speaker_interval.dart';
import 'package:noa/services/voice/notes/nemotron_note_pipeline.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

final _log = Logger('NemotronNoteClip');

/// Offline mode: one finished capture clip through
/// `nemotron-multispeaker` (`nemotronMultiSpeakerRun`).
///
/// Used when the Dev Tools switch is Offline, and for any clip a live stream
/// could not take (Nemotron still loading, stream failed mid-note).
class NemotronNoteClip {
  NemotronNoteClip(this._ref, this._pipeline);

  final Ref _ref;
  final NemotronNotePipeline _pipeline;

  /// Runs the pipeline on [pcm] (16 kHz mono). No Nemotron split (still
  /// loading, run failed, timed out) → speaker-id alone decides whether the
  /// clip is the user's voice, as the pre-Nemotron path did. Null means
  /// "send the clip's text without a speaker"; the reason is logged.
  Future<List<MultiSpeakerCaptureLine>?> run(List<double> pcm) async {
    final lines = await _split(pcm);
    if (lines != null) {
      return lines;
    }
    return _userOnly(pcm);
  }

  /// The Nemotron passes. Null = no split (logged).
  Future<List<MultiSpeakerCaptureLine>?> _split(List<double> pcm) async {
    final notReady = _pipeline.componentsNotReady();
    if (notReady != null) {
      return _fallback(notReady);
    }
    final identity = _pipeline.noteIdentity();
    if (identity == null) {
      return _fallback('no enrolled voiceprint');
    }
    // Frozen before naming: both passes see the same enrolled voices.
    final known = _pipeline.knownVoices(identity);
    final audio = Float32List.fromList(pcm);
    final timeout = Duration(seconds: 20 + (pcm.length / 16000 * 2).ceil());

    // Who spoke, without ASR. One voice → the live Whisper text is already
    // the clip's text; only 2+ voices need the per-turn decode, so Whisper
    // never runs twice on a one-person clip.
    final diarized = await _runPipeline(
      audio,
      _pipeline.settingsFor(identity, known: known, transcribe: false),
      timeout,
      transcribe: false,
    );
    if (diarized == null) {
      return null;
    }
    final names = _pipeline.nameVoices(
      diarized.voices,
      userVector: identity.user,
      userThreshold: identity.threshold,
    );
    if (speakerCount(diarized) <= 1) {
      return mapResult(diarized, names: names);
    }

    final whisperReady = await _ref
        .read(modelRegistryProvider.notifier)
        .ensureWhisperReadyForInference();
    if (!whisperReady) {
      return _fallback('whisper (encoder) not ready');
    }
    // Same audio + settings as the diarize pass → same SPEAKER_NN labels.
    final result = await _runPipeline(
      audio,
      _pipeline.settingsFor(identity, known: known, transcribe: true),
      timeout,
      transcribe: true,
    );
    if (result == null) {
      return null;
    }
    final unknown = {
      for (final t in result.turns)
        if (t.identity == null &&
            !names.named.containsKey(t.speaker) &&
            !names.asUser.contains(t.speaker))
          t.speaker,
    };
    if (unknown.isNotEmpty) {
      _log.info(
        '[MULTISPK] transcribe pass has labels the diarize pass did not '
        'name: ${unknown.join(',')} — sent unnamed',
      );
    }
    final lines = mapResult(result, names: names);
    if (lines.length > 1 && lines.every((l) => l.text.isEmpty)) {
      return _fallback('${lines.length} turns but no text');
    }
    return lines;
  }

  /// One pipeline pass, retried once after a rewire. Null = fallback (logged).
  Future<NemotronMultiSpeakerResult?> _runPipeline(
    Float32List audio,
    NemotronMultiSpeakerSettings settings,
    Duration timeout, {
    required bool transcribe,
  }) async {
    for (var attempt = 1; attempt <= 2; attempt++) {
      if (!await _pipeline.ensureStarted()) {
        _fallback('pipeline start failed');
        return null;
      }
      final watch = Stopwatch()..start();
      try {
        final result = await QlipSdk.nemotronMultiSpeakerRun(
          modelName: NemotronNotePipeline.pipelineModelName,
          audio: audio,
          settings: settings,
        ).timeout(timeout);
        _logResult(
          result,
          watch.elapsedMilliseconds,
          audio.length,
          transcribe: transcribe,
        );
        return result;
      } on TimeoutException {
        _fallback('run timed out after ${timeout.inSeconds}s');
        return null;
      } catch (e) {
        _log.warning('[MULTISPK] run failed (attempt $attempt): $e');
        // A component may have been restarted under the pipeline: rewire.
        await _pipeline.release(reason: 'run_failed');
      }
    }
    _fallback('run failed twice');
    return null;
  }

  /// Distinct speakers across the result's turns.
  @visibleForTesting
  static int speakerCount(NemotronMultiSpeakerResult result) =>
      {for (final t in result.turns) t.speaker}.length;

  /// Maps pipeline turns to lines ordered by start time. One speaker → one
  /// line spanning the clip (the caller sends the live Whisper text); two or
  /// more → one line per turn. `identity == user` (or [ClipVoiceNames.asUser])
  /// → [SpeakerTurnLabel.user]; everyone else → [SpeakerTurnLabel.other]
  /// keyed by its `SPEAKER_NN` number.
  @visibleForTesting
  static List<MultiSpeakerCaptureLine> mapResult(
    NemotronMultiSpeakerResult result, {
    ClipVoiceNames names = const ClipVoiceNames(),
  }) {
    final turns = [...result.turns]..sort((a, b) => a.start.compareTo(b.start));
    if (turns.isEmpty) {
      return const [];
    }
    if (speakerCount(result) == 1) {
      final first = turns.first;
      var end = first.end;
      for (final t in turns) {
        if (t.end > end) {
          end = t.end;
        }
      }
      return [
        _line(
          first,
          names: names,
          start: first.start,
          end: end,
          text: turns
              .map((t) => t.text.trim())
              .where((t) => t.isNotEmpty)
              .join(' '),
        ),
      ];
    }
    return [
      for (final t in turns)
        _line(t, names: names, start: t.start, end: t.end, text: t.text.trim()),
    ];
  }

  static MultiSpeakerCaptureLine _line(
    SpeakerTurn turn, {
    required ClipVoiceNames names,
    required double start,
    required double end,
    required String text,
  }) {
    final index = turn.index >= 0 ? turn.index : 0;
    final isUser =
        turn.identity == NemotronNotePipeline.userIdentity ||
        names.asUser.contains(turn.speaker);
    return MultiSpeakerCaptureLine(
      sessionSpeaker: isUser
          ? null
          : (turn.identity ?? names.named[turn.speaker]),
      turn: LabeledSpeakerTurn(
        interval: SpeakerInterval(
          startSec: start,
          endSec: end,
          speakerIndex: index,
        ),
        label: isUser ? SpeakerTurnLabel.user : SpeakerTurnLabel.other,
        score: 0,
        accepted: isUser,
        globalSpeakerId: index,
      ),
      text: text,
    );
  }

  void _logResult(
    NemotronMultiSpeakerResult result,
    int wallMs,
    int samples, {
    required bool transcribe,
  }) {
    final stages = result.profile.entries
        .where((e) => e.key.endsWith('_ms'))
        .map((e) => '${e.key}=${e.value.round()}')
        .join(' ');
    final voices = result.voices
        .map(
          (v) =>
              '${v.speaker}:${v.identity ?? '-'}'
              '${v.identityScore == null ? '' : '@${v.identityScore!.toStringAsFixed(2)}'}'
              '/${v.embeddingSeconds.toStringAsFixed(1)}s',
        )
        .join(' ');
    _log.info(
      '[MULTISPK] ${transcribe ? 'transcribe' : 'diarize'} '
      '${speakerCount(result)} speaker(s), ${result.turns.length} turn(s), '
      'audio=${(samples / 16000).toStringAsFixed(1)}s, '
      'wall=$wallMs ms ($stages) voices=[$voices]',
    );
  }

  /// Speaker-id verify of the whole clip against the enrolled voice: the
  /// user → one user line over the clip; anyone else, no enrollment or
  /// speaker-id not resident → null (sent without a speaker).
  Future<List<MultiSpeakerCaptureLine>?> _userOnly(List<double> pcm) async {
    final identity = _pipeline.noteIdentity();
    final sidReady =
        _ref.read(modelRegistryProvider)[ModelId.speakerId]?.isReady ?? false;
    if (identity == null || !sidReady) {
      _log.info(
        '[MULTISPK] speaker-id fallback skipped '
        '(enrolled=${identity != null} sid=$sidReady)',
      );
      return null;
    }
    // Every loud 2 s window must be the user — verify() only ever embeds the
    // first 2 s, so one call let a clip that starts with the user and goes
    // on with someone else come out as all "You".
    final windows = voicedWindowStarts(pcm);
    final one = windows.length == 1;
    final need =
        identity.threshold + (one ? NemotronNotePipeline.shortUserMargin : 0);
    final service = _ref.read(speakerIdNotifierProvider.notifier).service;
    final scores = <double>[];
    for (final start in windows) {
      final end = (start + SpeakerIdConstants.enrollEmbedWindowSamples).clamp(
        0,
        pcm.length,
      );
      final (_, score) = await service.verify(
        pcm.sublist(start, end),
        modelReady: true,
        threshold: need,
      );
      scores.add(score);
    }
    // verify() fails open as (true, 0.0) — no real match, never the user.
    final isUser = scores.isNotEmpty && scores.every((s) => s > 0 && s >= need);
    _log.info(
      '[MULTISPK] speaker-id fallback: ${isUser ? 'user' : 'not the user'} '
      '(windows=${scores.length} '
      'scores=${scores.map((s) => s.toStringAsFixed(2)).join(',')} '
      'need=${need.toStringAsFixed(2)})',
    );
    if (!isUser) {
      return null;
    }
    return [userOnlyLine(endSec: pcm.length / 16000)];
  }

  /// Start samples of the 2 s windows worth checking: the loud ones (at least
  /// a quarter of the loudest window's RMS), at most [maxWindows], spread over
  /// the clip. A clip shorter than one window is one window.
  @visibleForTesting
  static List<int> voicedWindowStarts(List<double> pcm, {int maxWindows = 6}) {
    const size = SpeakerIdConstants.enrollEmbedWindowSamples;
    if (pcm.isEmpty) {
      return const [];
    }
    if (pcm.length <= size) {
      return const [0];
    }
    final starts = <int>[];
    final rms = <double>[];
    for (var s = 0; s + size ~/ 2 <= pcm.length; s += size) {
      final e = (s + size).clamp(0, pcm.length);
      starts.add(s);
      rms.add(SpeakerIdService.computeRms(pcm.sublist(s, e)));
    }
    final loudest = rms.fold<double>(0, (a, b) => b > a ? b : a);
    if (loudest <= 0) {
      return const [];
    }
    final voiced = [
      for (var i = 0; i < starts.length; i++)
        if (rms[i] >= loudest * 0.25) starts[i],
    ];
    if (voiced.length <= maxWindows) {
      return voiced;
    }
    final step = voiced.length / maxWindows;
    return [for (var i = 0; i < maxWindows; i++) voiced[(i * step).floor()]];
  }

  /// One user line spanning the clip; text left to the caller (the live
  /// Whisper text), like the one-speaker [mapResult] case.
  @visibleForTesting
  static MultiSpeakerCaptureLine userOnlyLine({required double endSec}) {
    return MultiSpeakerCaptureLine(
      turn: LabeledSpeakerTurn(
        interval: SpeakerInterval(startSec: 0, endSec: endSec, speakerIndex: 0),
        label: SpeakerTurnLabel.user,
        score: 0,
        accepted: true,
        globalSpeakerId: 0,
      ),
      text: '',
    );
  }

  List<MultiSpeakerCaptureLine>? _fallback(String reason) {
    _log.info('[MULTISPK] no speaker split: $reason');
    return null;
  }
}
