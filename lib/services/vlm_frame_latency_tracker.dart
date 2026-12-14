import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/core/utils/embedding_validation.dart';
import 'package:noa/services/voice/voice_turn_latency_tracker.dart'
    show formatVoiceLatencyDuration;

final _log = Logger('VlmFrameLatency');

/// How a captured frame left the pipeline.
enum VlmFrameOutcome {
  /// Still moving through the pipeline.
  inFlight,

  /// MobileCLIP judged the scene unchanged — discarded before any buffer.
  skippedByClip,

  /// Captioned and published.
  captioned,

  /// Evicted from the caption queue or the deferred buffer by a cap.
  dropped,

  /// Caption or embedding failed.
  failed,
}

extension VlmFrameOutcomeLabel on VlmFrameOutcome {
  String get label => switch (this) {
    VlmFrameOutcome.inFlight => 'in flight',
    VlmFrameOutcome.skippedByClip => 'same scene',
    VlmFrameOutcome.captioned => 'published',
    VlmFrameOutcome.dropped => 'dropped',
    VlmFrameOutcome.failed => 'failed',
  };
}

int? _deltaMs(DateTime? start, DateTime? end) {
  if (start == null || end == null) {
    return null;
  }
  final ms = end.difference(start).inMilliseconds;
  return ms < 0 ? null : ms;
}

/// One stage row: a timing ([ms] + [note]) or a plain [text] value.
@immutable
class VlmStageRow {
  const VlmStageRow(this.label, this.ms, this.note) : text = null;

  const VlmStageRow.text(this.label, String this.text) : ms = null, note = '';

  final String label;
  final int? ms;
  final String note;
  final String? text;
}

@immutable
class VlmStageSection {
  const VlmStageSection(this.title, this.rows);

  final String title;
  final List<VlmStageRow> rows;
}

/// Session counts across every frame (history keeps only the last 12).
@immutable
class VlmPipelineCounters {
  const VlmPipelineCounters({
    this.captured = 0,
    this.rawUploaded = 0,
    this.clipSkipped = 0,
    this.sentWithEmbedding = 0,
    this.sentCaptionOnly = 0,
    this.dropped = 0,
    this.failed = 0,
  });

  final int captured;
  final int rawUploaded;
  final int clipSkipped;
  final int sentWithEmbedding;
  final int sentCaptionOnly;
  final int dropped;
  final int failed;

  VlmPipelineCounters copyWith({
    int? captured,
    int? rawUploaded,
    int? clipSkipped,
    int? sentWithEmbedding,
    int? sentCaptionOnly,
    int? dropped,
    int? failed,
  }) {
    return VlmPipelineCounters(
      captured: captured ?? this.captured,
      rawUploaded: rawUploaded ?? this.rawUploaded,
      clipSkipped: clipSkipped ?? this.clipSkipped,
      sentWithEmbedding: sentWithEmbedding ?? this.sentWithEmbedding,
      sentCaptionOnly: sentCaptionOnly ?? this.sentCaptionOnly,
      dropped: dropped ?? this.dropped,
      failed: failed ?? this.failed,
    );
  }
}

/// Milestone timestamps for one captured frame, shutter to publish.
///
/// Every stage is split into what it actually was: moving bytes (transfer),
/// loading or unloading a model, running a model (inference), or waiting for
/// the voice gate / the Gemma drain. The box totals those four buckets.
@immutable
class VlmFrameLatencyRecord {
  const VlmFrameLatencyRecord({
    required this.frameIndex,
    required this.captureAt,
    required this.device,
    required this.jpegBytes,
    this.jpegAt,
    this.rawSentAt,
    this.clipGateAt,
    this.clipStartAt,
    this.clipEndAt,
    this.sceneSimilarity,
    this.sceneChanged,
    this.queuedAt,
    this.deferredAt,
    this.pipelineStartAt,
    this.vlmLoadStartAt,
    this.captionStartAt,
    this.captionFirstTokenAt,
    this.captionEndAt,
    this.vlmParkStartAt,
    this.vlmParkEndAt,
    this.publishedAt,
    this.embedStartAt,
    this.gemmaReadyAt,
    this.gemmaWasWarm,
    this.embedEndAt,
    this.captionChars,
    this.embedDim,
    this.embedFingerprint,
    this.tokensPerSecond,
    this.ttftSeconds,
    this.outcome = VlmFrameOutcome.inFlight,
    this.note,
  });

  final int frameIndex;

  /// Phone asked Halo for the shot.
  final DateTime captureAt;
  final String device;
  final int jpegBytes;

  /// JPEG fully received on the phone.
  final DateTime? jpegAt;

  /// Raw `user_image` finished uploading to LiveKit.
  final DateTime? rawSentAt;

  /// Entered the scene gate (before any CLIP load).
  final DateTime? clipGateAt;

  /// CLIP resident — inference starts.
  final DateTime? clipStartAt;
  final DateTime? clipEndAt;
  final double? sceneSimilarity;
  final bool? sceneChanged;

  /// Entered the caption queue directly (gate clear).
  final DateTime? queuedAt;

  /// Parked in the deferred buffer because the caption gate was blocked.
  final DateTime? deferredAt;

  /// Caption pipeline picked the frame up — Whisper unload starts.
  final DateTime? pipelineStartAt;

  /// Whisper unloaded — VLM engine load starts.
  final DateTime? vlmLoadStartAt;

  /// VLM ready — caption inference starts.
  final DateTime? captionStartAt;
  final DateTime? captionFirstTokenAt;
  final DateTime? captionEndAt;

  /// VLM engines parked after the queue drained (null while still armed).
  final DateTime? vlmParkStartAt;
  final DateTime? vlmParkEndAt;

  /// `user_image_caption` record sent.
  final DateTime? publishedAt;

  /// Gemma drain picked this caption up — Gemma load starts.
  final DateTime? embedStartAt;

  /// Gemma resident — embedding inference starts.
  final DateTime? gemmaReadyAt;

  /// Gemma was already loaded by an earlier caption in the same drain.
  final bool? gemmaWasWarm;
  final DateTime? embedEndAt;

  final int? captionChars;
  final int? embedDim;

  /// CRC-32 + first floats of the embedding bytes sent in the caption record,
  /// for comparing against what the receiver decoded.
  final EmbeddingWireFingerprint? embedFingerprint;

  final double? tokensPerSecond;

  /// Reported by the caption stream itself — preferred over clock deltas.
  final double? ttftSeconds;

  final VlmFrameOutcome outcome;
  final String? note;

  bool get isTerminal => outcome != VlmFrameOutcome.inFlight;

  // ── Transfer ───────────────────────────────────────────────────────────────

  /// Capture request → JPEG on the phone (Halo camera + BLE transfer).
  int? get haloCaptureMs => _deltaMs(captureAt, jpegAt);

  /// Raw `user_image` upload to LiveKit (awaited before CLIP).
  int? get rawUploadMs => _deltaMs(jpegAt, rawSentAt);

  /// Record send on `user_image_caption` after the last model finished.
  int? get recordSendMs => _deltaMs(embedEndAt ?? captionEndAt, publishedAt);

  // ── Model load / unload ────────────────────────────────────────────────────

  /// CLIP load inside the scene gate (≈0 when resident).
  int? get clipLoadMs => _deltaMs(clipGateAt, clipStartAt);

  /// Whisper encoder unload to free the NPU for the VLM.
  int? get whisperUnloadMs => _deltaMs(pipelineStartAt, vlmLoadStartAt);

  /// VLM engine components reloaded from park.
  int? get vlmLoadMs => _deltaMs(vlmLoadStartAt, captionStartAt);

  /// VLM engines parked after the caption queue drained.
  int? get vlmParkMs => _deltaMs(vlmParkStartAt, vlmParkEndAt);

  /// Gemma load for this caption (≈0 when warm from the same drain).
  int? get gemmaLoadMs => _deltaMs(embedStartAt, gemmaReadyAt);

  // ── Inference ──────────────────────────────────────────────────────────────

  /// MobileCLIP scoring — runs on every frame, including skipped ones.
  int? get clipMs => _deltaMs(clipStartAt, clipEndAt);

  /// Image encode + prefill + first token. Reported by the stream itself.
  int? get captionTtftMs {
    final reported = ttftSeconds;
    if (reported != null && reported.isFinite && reported >= 0) {
      return (reported * 1000).round();
    }
    return _deltaMs(captionStartAt, captionFirstTokenAt);
  }

  /// Full caption inference (prefill + decode).
  int? get captionMs => _deltaMs(captionStartAt, captionEndAt);

  /// Token decode after the first token.
  int? get captionDecodeMs {
    final total = captionMs;
    final ttft = captionTtftMs;
    if (total == null || ttft == null || total < ttft) {
      return null;
    }
    return total - ttft;
  }

  /// Gemma embedding inference only (no load).
  int? get embedInferMs => _deltaMs(gemmaReadyAt ?? embedStartAt, embedEndAt);

  /// Gemma load + inference.
  int? get embedMs => _deltaMs(embedStartAt, embedEndAt);

  // ── Waiting ────────────────────────────────────────────────────────────────

  /// Frame waited for the caption gate (voice, note, TTS…) before pickup.
  int? get queueWaitMs => _deltaMs(deferredAt ?? queuedAt, pipelineStartAt);

  /// Caption done → Gemma drain picked it up, minus the VLM park inside it.
  int? get embedDrainWaitMs {
    final gap = _deltaMs(captionEndAt, embedStartAt);
    if (gap == null) {
      return null;
    }
    final park =
        vlmParkEndAt != null &&
            embedStartAt != null &&
            !vlmParkEndAt!.isAfter(embedStartAt!)
        ? (vlmParkMs ?? 0)
        : 0;
    return math.max(0, gap - park);
  }

  // ── Totals ─────────────────────────────────────────────────────────────────

  /// Shutter to record on the wire — the number that matters end to end.
  int? get shutterToPublishMs => _deltaMs(captureAt, publishedAt);

  int _sum(List<int?> parts) => parts.whereType<int>().fold(0, (a, b) => a + b);

  int get transferTotalMs => _sum([haloCaptureMs, rawUploadMs, recordSendMs]);

  int get loadUnloadTotalMs {
    final parkCounts =
        vlmParkEndAt != null &&
        publishedAt != null &&
        !vlmParkEndAt!.isAfter(publishedAt!);
    return _sum([
      clipLoadMs,
      whisperUnloadMs,
      vlmLoadMs,
      if (parkCounts) vlmParkMs,
      gemmaLoadMs,
    ]);
  }

  int get inferenceTotalMs => _sum([clipMs, captionMs, embedInferMs]);

  int get waitingTotalMs => _sum([queueWaitMs, embedDrainWaitMs]);

  /// Stage rows grouped by section — the single source for the ASCII box
  /// and the Dev Tools panel, so the two can never drift apart.
  List<VlmStageSection> stageSections() {
    final sim = sceneSimilarity;
    final gateNote = sim == null
        ? '(infer · first frame)'
        : '(infer · sim ${sim.toStringAsFixed(2)}, '
              '${sceneChanged == true ? 'changed' : 'same scene'})';
    final tps = tokensPerSecond;
    final embedUsed = embedStartAt != null;
    final fp = embedFingerprint;

    final totals = <VlmStageRow>[
      VlmStageRow(
        '= Model load / unload',
        loadUnloadTotalMs,
        '(3 + 6 + 7 + 10 + 12)',
      ),
      VlmStageRow('= Inference', inferenceTotalMs, '(4 + 8 + 9 + 13)'),
      VlmStageRow('= Waiting', waitingTotalMs, '(5 + 11)'),
      VlmStageRow('= Transfer', transferTotalMs, '(1 + 2 + 14)'),
    ];
    final total = shutterToPublishMs;
    if (total != null) {
      final other =
          total -
          loadUnloadTotalMs -
          inferenceTotalMs -
          waitingTotalMs -
          transferTotalMs;
      if (other >= 100) {
        totals.add(VlmStageRow('= Other', other, '(handoffs between stages)'));
      }
    }
    totals.add(VlmStageRow('= Shutter → record sent', total, ''));

    return [
      VlmStageSection('CAPTURE', [
        VlmStageRow('1. Halo capture + BLE', haloCaptureMs, '(transfer)'),
        VlmStageRow('2. Raw user_image upload', rawUploadMs, '(transfer)'),
        VlmStageRow(
          '3. CLIP load',
          clipLoadMs,
          clipLoadMs != null && clipLoadMs! < 50
              ? '(load · resident)'
              : '(load)',
        ),
        VlmStageRow('4. CLIP scene gate', clipMs, gateNote),
      ]),
      VlmStageSection('CAPTION · VLM', [
        VlmStageRow(
          '5. Wait for caption gate',
          queueWaitMs,
          deferredAt != null
              ? '(wait · deferred, gate blocked)'
              : '(wait · queue)',
        ),
        VlmStageRow(
          '6. Whisper unload',
          whisperUnloadMs,
          '(unload · free NPU)',
        ),
        VlmStageRow('7. VLM engine load', vlmLoadMs, '(load · parked → ready)'),
        VlmStageRow(
          '8. Prefill + first token',
          captionTtftMs,
          '(infer · image encode, ttft)',
        ),
        VlmStageRow(
          '9. Caption decode',
          captionDecodeMs,
          '(infer · ${captionChars ?? 0} ch'
              '${tps != null ? ' @ ${tps.toStringAsFixed(1)} tok/s' : ''})',
        ),
        VlmStageRow(
          '10. VLM park',
          vlmParkMs,
          vlmParkMs == null ? '(still armed for next frame)' : '(unload)',
        ),
      ]),
      VlmStageSection('EMBEDDING · GEMMA', [
        VlmStageRow(
          '11. Wait for embed drain',
          embedDrainWaitMs,
          embedUsed ? '(wait · true idle)' : '(not used)',
        ),
        VlmStageRow(
          '12. Gemma load',
          gemmaLoadMs,
          !embedUsed
              ? '(not used)'
              : gemmaWasWarm == true
              ? '(load · warm from same drain)'
              : '(load · cold)',
        ),
        VlmStageRow(
          '13. Gemma embed',
          embedInferMs,
          embedDim != null ? '(infer · dim $embedDim)' : '(not used)',
        ),
        VlmStageRow(
          '14. Record send',
          recordSendMs,
          embedDim != null
              ? '(transfer · caption + embedding)'
              : '(transfer · caption only)',
        ),
        if (fp != null) ...[
          VlmStageRow.text('    Embedding first 4', fp.headLabel),
          VlmStageRow.text(
            '    Embedding crc32',
            '${fp.crc32Hex}  (${fp.byteLength} B float32 LE)',
          ),
        ],
      ]),
      VlmStageSection('TOTALS', totals),
    ];
  }

  /// One row per stage, grouped, then the four buckets and their sum.
  String formatAsciiBox() => formatAsciiBoxChunks().join();

  /// The box split into sections, each short enough that a single log line
  /// is not truncated by the iOS console (~1 KB per `print`).
  List<String> formatAsciiBoxChunks() {
    const width = 76;
    String row(String label, String value) {
      final line = '│ ${label.padRight(28)}: $value';
      return '${line.padRight(width - 1)}│\n';
    }

    final sections = stageSections();
    final chunks = <String>[];
    for (var i = 0; i < sections.length; i++) {
      final buf = StringBuffer();
      if (i == 0) {
        const title = ' [VLM FRAME LATENCY] ';
        const side = (width - 2 - title.length) ~/ 2;
        buf.write(
          '┌${'─' * side}$title${'─' * (width - 2 - side - title.length)}┐\n',
        );
        final kb = (jpegBytes / 1024).round();
        buf.write(
          row(
            'Frame #$frameIndex  •  $device  •  $kb KB',
            '${outcome.label}${note != null ? ' ($note)' : ''}',
          ),
        );
      }
      final head = '─ ${sections[i].title} ';
      buf.write('├$head${'─' * (width - 2 - head.length)}┤\n');
      for (final r in sections[i].rows) {
        final value =
            r.text ??
            '${(r.ms == null ? '—' : formatVoiceLatencyDuration(r.ms!)).padLeft(8)}'
                '  ${r.note}';
        buf.write(row(r.label, value));
      }
      if (i == sections.length - 1) {
        buf.write('└${'─' * (width - 2)}┘\n');
      }
      chunks.add(buf.toString());
    }
    return chunks;
  }

  VlmFrameLatencyRecord copyWith({
    DateTime? jpegAt,
    DateTime? rawSentAt,
    DateTime? clipGateAt,
    DateTime? clipStartAt,
    DateTime? clipEndAt,
    double? sceneSimilarity,
    bool? sceneChanged,
    DateTime? queuedAt,
    DateTime? deferredAt,
    DateTime? pipelineStartAt,
    DateTime? vlmLoadStartAt,
    DateTime? captionStartAt,
    DateTime? captionFirstTokenAt,
    DateTime? captionEndAt,
    DateTime? vlmParkStartAt,
    DateTime? vlmParkEndAt,
    DateTime? publishedAt,
    DateTime? embedStartAt,
    DateTime? gemmaReadyAt,
    bool? gemmaWasWarm,
    DateTime? embedEndAt,
    int? captionChars,
    int? embedDim,
    EmbeddingWireFingerprint? embedFingerprint,
    double? tokensPerSecond,
    double? ttftSeconds,
    VlmFrameOutcome? outcome,
    String? note,
  }) {
    return VlmFrameLatencyRecord(
      frameIndex: frameIndex,
      captureAt: captureAt,
      device: device,
      jpegBytes: jpegBytes,
      jpegAt: jpegAt ?? this.jpegAt,
      rawSentAt: rawSentAt ?? this.rawSentAt,
      clipGateAt: clipGateAt ?? this.clipGateAt,
      clipStartAt: clipStartAt ?? this.clipStartAt,
      clipEndAt: clipEndAt ?? this.clipEndAt,
      sceneSimilarity: sceneSimilarity ?? this.sceneSimilarity,
      sceneChanged: sceneChanged ?? this.sceneChanged,
      queuedAt: queuedAt ?? this.queuedAt,
      deferredAt: deferredAt ?? this.deferredAt,
      pipelineStartAt: pipelineStartAt ?? this.pipelineStartAt,
      vlmLoadStartAt: vlmLoadStartAt ?? this.vlmLoadStartAt,
      captionStartAt: captionStartAt ?? this.captionStartAt,
      captionFirstTokenAt: captionFirstTokenAt ?? this.captionFirstTokenAt,
      captionEndAt: captionEndAt ?? this.captionEndAt,
      vlmParkStartAt: vlmParkStartAt ?? this.vlmParkStartAt,
      vlmParkEndAt: vlmParkEndAt ?? this.vlmParkEndAt,
      publishedAt: publishedAt ?? this.publishedAt,
      embedStartAt: embedStartAt ?? this.embedStartAt,
      gemmaReadyAt: gemmaReadyAt ?? this.gemmaReadyAt,
      gemmaWasWarm: gemmaWasWarm ?? this.gemmaWasWarm,
      embedEndAt: embedEndAt ?? this.embedEndAt,
      captionChars: captionChars ?? this.captionChars,
      embedDim: embedDim ?? this.embedDim,
      embedFingerprint: embedFingerprint ?? this.embedFingerprint,
      tokensPerSecond: tokensPerSecond ?? this.tokensPerSecond,
      ttftSeconds: ttftSeconds ?? this.ttftSeconds,
      outcome: outcome ?? this.outcome,
      note: note ?? this.note,
    );
  }

  /// One dev-tools line: what came in, what each bucket cost, what went out.
  String get summaryLine {
    final parts = <String>['#$frameIndex'];
    parts.add('${(jpegBytes / 1024).toStringAsFixed(0)}KB');
    if (clipMs != null) {
      final sim = sceneSimilarity;
      parts.add(
        'clip ${clipMs}ms'
        '${sim == null ? '' : ' sim=${sim.toStringAsFixed(2)}'}',
      );
    }
    if (outcome == VlmFrameOutcome.skippedByClip) {
      parts.add('same scene');
      return parts.join('  ');
    }
    if (captionMs != null) {
      final ttft = captionTtftMs;
      parts.add(
        'caption ${_secs(captionMs!)}'
        '${ttft == null ? '' : ' ttft ${ttft}ms'}',
      );
    }
    if (embedInferMs != null) {
      parts.add(
        'embed ${embedInferMs}ms${embedDim == null ? '' : ' ${embedDim}d'}',
      );
    }
    if (shutterToPublishMs != null) {
      parts.add(
        'load ${_secs(loadUnloadTotalMs)}  infer ${_secs(inferenceTotalMs)}  '
        'wait ${_secs(waitingTotalMs)}  transfer ${_secs(transferTotalMs)}',
      );
    }
    final fp = embedFingerprint;
    if (fp != null) {
      parts.add('crc32=${fp.crc32Hex} head=${fp.headLabel}');
    }
    if (shutterToPublishMs != null) {
      parts.add('total ${_secs(shutterToPublishMs!)}');
    }
    parts.add(outcome.label);
    return parts.join('  ');
  }

  static String _secs(int ms) {
    if (ms < 1000) {
      return '${ms}ms';
    }
    return '${(ms / 1000).toStringAsFixed(1)}s';
  }
}

@immutable
class VlmFrameLatencyState {
  const VlmFrameLatencyState({
    this.history = const [],
    this.counters = const VlmPipelineCounters(),
  });

  /// Newest first. Terminal and in-flight frames together.
  final List<VlmFrameLatencyRecord> history;

  /// Session totals — not capped like [history].
  final VlmPipelineCounters counters;

  /// Newest frame that reached a terminal outcome.
  VlmFrameLatencyRecord? get latestTerminal {
    for (final r in history) {
      if (r.isTerminal) {
        return r;
      }
    }
    return null;
  }

  VlmFrameLatencyRecord? get latest => history.isEmpty ? null : history.first;

  /// Median shutter-to-publish over completed frames, for a stable headline.
  int? get medianShutterToPublishMs {
    final values =
        history
            .map((r) => r.shutterToPublishMs)
            .whereType<int>()
            .toList(growable: false)
          ..sort();
    if (values.isEmpty) {
      return null;
    }
    return values[values.length ~/ 2];
  }
}

/// Per-frame stage timing for the vision pipeline.
///
/// Frames are keyed by capture timestamp because they cross three services
/// (photo handler, scene gate, VLM service) with no shared object identity.
class VlmFrameLatencyTracker extends Notifier<VlmFrameLatencyState> {
  /// Only builds that can open Dev Tools (debug, `dev` flavour) track;
  /// store builds can neither show nor log this, so they skip the work.
  static bool get _tracking => developerModeAllowed;

  static const int _maxHistory = 12;

  int _frameCounter = 0;

  @override
  VlmFrameLatencyState build() => const VlmFrameLatencyState();

  int _key(DateTime captureAt) => captureAt.millisecondsSinceEpoch;

  int _indexOf(DateTime captureAt) {
    final key = _key(captureAt);
    return state.history.indexWhere((r) => _key(r.captureAt) == key);
  }

  void _replace(int index, VlmFrameLatencyRecord record) {
    final next = [...state.history];
    next[index] = record;
    state = VlmFrameLatencyState(
      history: List.unmodifiable(next),
      counters: state.counters,
    );
  }

  /// JPEG arrived from Halo — opens a record. Safe to call for every capture.
  void startFrame({
    required DateTime captureAt,
    required String device,
    required int jpegBytes,
  }) {
    if (!_tracking) {
      return;
    }
    if (_indexOf(captureAt) >= 0) {
      return;
    }
    _frameCounter++;
    final record = VlmFrameLatencyRecord(
      frameIndex: _frameCounter,
      captureAt: captureAt,
      device: device,
      jpegBytes: jpegBytes,
      jpegAt: DateTime.now(),
    );
    _count((c) => c.copyWith(captured: c.captured + 1));
    final next = [
      record,
      ...state.history,
    ].take(_maxHistory).toList(growable: false);
    state = VlmFrameLatencyState(
      history: List.unmodifiable(next),
      counters: state.counters,
    );
  }

  /// Applies [update] to the frame captured at [captureAt], if still tracked.
  void _update(
    DateTime captureAt,
    VlmFrameLatencyRecord Function(VlmFrameLatencyRecord) update,
  ) {
    final index = _indexOf(captureAt);
    if (index < 0) {
      return;
    }
    _replace(index, update(state.history[index]));
  }

  void _count(VlmPipelineCounters Function(VlmPipelineCounters) bump) {
    state = VlmFrameLatencyState(
      history: state.history,
      counters: bump(state.counters),
    );
  }

  VlmFrameLatencyRecord? _recordFor(DateTime captureAt) {
    final index = _indexOf(captureAt);
    return index < 0 ? null : state.history[index];
  }

  void recordRawSent(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(rawSentAt: DateTime.now()));
    _count((c) => c.copyWith(rawUploaded: c.rawUploaded + 1));
  }

  /// Scene gate entered — CLIP load (if any) starts.
  void recordClipGate(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(clipGateAt: DateTime.now()));
  }

  void recordClipStart(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(clipStartAt: DateTime.now()));
  }

  void recordClipEnd({
    required DateTime captureAt,
    required double? similarity,
    required bool changed,
  }) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(
        clipEndAt: DateTime.now(),
        sceneSimilarity: similarity,
        sceneChanged: changed,
        outcome: changed ? null : VlmFrameOutcome.skippedByClip,
      ),
    );
    if (!changed) {
      _count((c) => c.copyWith(clipSkipped: c.clipSkipped + 1));
      // Skipped frames left no trace in the log, so a CLIP skip and a lost
      // frame looked identical.
      final record = _recordFor(captureAt);
      if (record != null) {
        _log.info('[VLM_LATENCY] ${record.summaryLine}');
      }
    }
  }

  void recordQueued(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(queuedAt: DateTime.now()));
  }

  void recordDeferred(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(deferredAt: DateTime.now()));
  }

  /// Caption pipeline picked the frame up — Whisper unload starts.
  void recordCaptionPipelineStart(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(pipelineStartAt: DateTime.now()));
  }

  /// Whisper unloaded — VLM engine load starts.
  void recordVlmLoadStart(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(vlmLoadStartAt: DateTime.now()));
  }

  /// VLM ready — caption inference starts.
  void recordCaptionStart(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(captionStartAt: DateTime.now()));
  }

  void recordCaptionEnd({
    required DateTime captureAt,
    required int captionChars,
    double? tokensPerSecond,
    double? ttftSeconds,
  }) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(
        captionEndAt: DateTime.now(),
        captionChars: captionChars,
        tokensPerSecond: tokensPerSecond,
        ttftSeconds: ttftSeconds,
      ),
    );
  }

  /// VLM engines parked once the queue drained, attributed to the last
  /// captioned frame.
  void recordVlmPark({
    required DateTime captureAt,
    required DateTime startAt,
    required DateTime endAt,
  }) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(vlmParkStartAt: startAt, vlmParkEndAt: endAt),
    );
  }

  /// Record sent. With [embeddingAttached] the box waits for
  /// [recordEmbedSent] so it prints once, with the fingerprint.
  void recordPublished(DateTime captureAt, {bool embeddingAttached = false}) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(
        publishedAt: DateTime.now(),
        outcome: VlmFrameOutcome.captioned,
      ),
    );
    _count(
      (c) => embeddingAttached
          ? c.copyWith(sentWithEmbedding: c.sentWithEmbedding + 1)
          : c.copyWith(sentCaptionOnly: c.sentCaptionOnly + 1),
    );
    if (!embeddingAttached) {
      _logFinal(captureAt);
    }
  }

  /// Gemma drain picked the caption up — Gemma load starts.
  void recordEmbedStart(DateTime captureAt) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(embedStartAt: DateTime.now()));
  }

  /// Gemma resident — embedding inference starts.
  void recordGemmaReady({required DateTime captureAt, required bool wasWarm}) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(gemmaReadyAt: DateTime.now(), gemmaWasWarm: wasWarm),
    );
  }

  void recordEmbedEnd({required DateTime captureAt, int? embedDim}) {
    if (!_tracking) {
      return;
    }
    _update(
      captureAt,
      (r) => r.copyWith(embedEndAt: DateTime.now(), embedDim: embedDim),
    );
  }

  /// Caption record with embedding left the device — stamps what was sent and
  /// prints the completed box once.
  void recordEmbedSent({
    required DateTime captureAt,
    required EmbeddingWireFingerprint fingerprint,
  }) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(embedFingerprint: fingerprint));
    _logFinal(captureAt);
  }

  void _logFinal(DateTime captureAt) {
    final record = _recordFor(captureAt);
    if (record == null) {
      return;
    }
    _log.info('[VLM_LATENCY] ${record.summaryLine}');
    for (final chunk in record.formatAsciiBoxChunks()) {
      _log.info('\n${chunk.trimRight()}');
    }
  }

  /// Terminal state for a frame that did not publish.
  void recordOutcome({
    required DateTime captureAt,
    required VlmFrameOutcome outcome,
    String? note,
  }) {
    if (!_tracking) {
      return;
    }
    _update(captureAt, (r) => r.copyWith(outcome: outcome, note: note));
    if (outcome == VlmFrameOutcome.dropped) {
      _count((c) => c.copyWith(dropped: c.dropped + 1));
    } else if (outcome == VlmFrameOutcome.failed) {
      _count((c) => c.copyWith(failed: c.failed + 1));
    }
  }

  void clear() {
    _frameCounter = 0;
    state = const VlmFrameLatencyState();
  }
}

final vlmFrameLatencyTrackerProvider =
    NotifierProvider<VlmFrameLatencyTracker, VlmFrameLatencyState>(() {
      return VlmFrameLatencyTracker();
    });
