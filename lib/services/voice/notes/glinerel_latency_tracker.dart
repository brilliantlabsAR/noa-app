import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/providers/developer_mode_provider.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';

/// Where a GLiNEREL run's text came from.
enum GlinerelSource {
  note('Note line'),
  conversingUser('Your turn'),
  conversingNoa('Noa reply');

  const GlinerelSource(this.label);
  final String label;
}

/// One GLiNEREL run (or a line that went without one), for the Dev Tools
/// latency panel.
@immutable
class GlinerelRunRecord {
  const GlinerelRunRecord({
    required this.at,
    required this.source,
    required this.mode,
    required this.chars,
    required this.outcome,
    this.tagged = false,
    this.queuedMs,
    this.callAMs,
    this.callBMs,
    this.totalMs,
    this.entities,
    this.relations,
    this.text = '',
    this.foundEntities = const [],
    this.foundRelations = const [],
  });

  final DateTime at;
  final GlinerelSource source;
  final CapturedSpeechNlpMode mode;
  final int chars;

  /// What happened, e.g. `sent with tags`, `measured (not sent)`, or the
  /// reason it went without tags.
  final String outcome;

  /// The run produced a block.
  final bool tagged;

  /// Later mode: how long the line waited on disk before its run.
  final int? queuedMs;
  final int? callAMs;
  final int? callBMs;

  /// Both calls plus merge.
  final int? totalMs;
  final int? entities;
  final int? relations;

  /// The line that was tagged, to compare with what the server stored.
  final String text;

  /// What the run found, e.g. `Sara (person 0.93)`.
  final List<String> foundEntities;

  /// e.g. `Sara -> works at -> Google (0.81)`.
  final List<String> foundRelations;
}

/// Readable entities and relations of a `glinerel-v1` [block] for Dev Tools.
({List<String> entities, List<String> relations}) glinerelFoundOf(
  Map<String, dynamic>? block,
) {
  String score(Object? value) =>
      value is num ? ' ${value.toStringAsFixed(2)}' : '';
  String spanText(Object? span) =>
      span is Map ? (span['text']?.toString() ?? '?') : '?';
  final entities = <String>[
    for (final e in (block?['entities'] as List?) ?? const [])
      if (e is Map) '${e['text']} (${e['label']}${score(e['score'])})',
  ];
  final relations = <String>[
    for (final r in (block?['relations'] as List?) ?? const [])
      if (r is Map)
        '${spanText(r['head'])} -> ${r['label']} -> ${spanText(r['tail'])}'
            ' (${score(r['score']).trim()})',
  ];
  return (entities: entities, relations: relations);
}

/// The numbers of the latest GLiNEREL load, to compare devices: model start,
/// warm-up, and the first real line after it.
@immutable
class GlinerelStartup {
  const GlinerelStartup({
    required this.device,
    required this.startModelMs,
    this.warmupMs,
    this.firstRunMs,
    this.firstRunChars,
  });

  /// e.g. `iPhone 13 · iOS 27.3`.
  final String device;

  /// `startModel` (from the compile cache, or the first compile).
  final int startModelMs;

  /// All warm-up calls; null when the warm-up failed.
  final int? warmupMs;

  /// Both calls of the first real line after the load.
  final int? firstRunMs;
  final int? firstRunChars;

  GlinerelStartup withFirstRun(int ms, int chars) => GlinerelStartup(
    device: device,
    startModelMs: startModelMs,
    warmupMs: warmupMs,
    firstRunMs: ms,
    firstRunChars: chars,
  );
}

@immutable
class GlinerelLatencyState {
  const GlinerelLatencyState({
    this.records = const [],
    this.tagged = 0,
    this.untagged = 0,
    this.laterQueueDepth = 0,
    this.startup,
  });

  /// Newest first, at most [GlinerelLatencyTracker.maxRecords].
  final List<GlinerelRunRecord> records;

  /// The latest load; null until GLiNEREL loads in this app run.
  final GlinerelStartup? startup;

  /// Note lines sent with a block since the app started.
  final int tagged;

  /// Note lines sent without one.
  final int untagged;

  /// Later mode: note lines waiting on disk.
  final int laterQueueDepth;

  GlinerelRunRecord? get last => records.isEmpty ? null : records.first;

  GlinerelLatencyState copyWith({
    List<GlinerelRunRecord>? records,
    int? tagged,
    int? untagged,
    int? laterQueueDepth,
    GlinerelStartup? startup,
  }) {
    return GlinerelLatencyState(
      records: records ?? this.records,
      tagged: tagged ?? this.tagged,
      untagged: untagged ?? this.untagged,
      laterQueueDepth: laterQueueDepth ?? this.laterQueueDepth,
      startup: startup ?? this.startup,
    );
  }
}

/// Recent GLiNEREL runs and note-line counts (Dev Tools; memory only).
class GlinerelLatencyTracker extends Notifier<GlinerelLatencyState> {
  /// Only builds that can open Dev Tools (debug, `dev` flavour) track;
  /// store builds can neither show nor log this, so they skip the work.
  static bool get _tracking => developerModeAllowed;

  /// The oldest run is dropped when a new one comes in.
  static const int maxRecords = 30;

  @override
  GlinerelLatencyState build() => const GlinerelLatencyState();

  /// Adds [record]. A note line counts as tagged or untagged; conversing
  /// runs are measured only and change no count. The first measured run
  /// after a load is kept in [GlinerelLatencyState.startup].
  void record(GlinerelRunRecord record) {
    if (!_tracking) {
      return;
    }
    final records = [record, ...state.records];
    final isNote = record.source == GlinerelSource.note;
    final startup = state.startup;
    final totalMs = record.totalMs;
    state = state.copyWith(
      records: records.length > maxRecords
          ? records.sublist(0, maxRecords)
          : records,
      tagged: isNote && record.tagged ? state.tagged + 1 : state.tagged,
      untagged: isNote && !record.tagged ? state.untagged + 1 : state.untagged,
      startup: startup != null && startup.firstRunMs == null && totalMs != null
          ? startup.withFirstRun(totalMs, record.chars)
          : null,
    );
  }

  /// A GLiNEREL load finished; the next measured run is its first run.
  void recordLoad({
    required String device,
    required int startModelMs,
    int? warmupMs,
  }) {
    if (!_tracking) {
      return;
    }
    state = state.copyWith(
      startup: GlinerelStartup(
        device: device,
        startModelMs: startModelMs,
        warmupMs: warmupMs,
      ),
    );
  }

  void setLaterQueueDepth(int depth) {
    if (!_tracking) {
      return;
    }
    if (depth != state.laterQueueDepth) {
      state = state.copyWith(laterQueueDepth: depth);
    }
  }

  /// Clears runs and counts; the load numbers stay.
  void clear() {
    state = GlinerelLatencyState(
      laterQueueDepth: state.laterQueueDepth,
      startup: state.startup,
    );
  }
}

final glinerelLatencyTrackerProvider =
    NotifierProvider<GlinerelLatencyTracker, GlinerelLatencyState>(
      GlinerelLatencyTracker.new,
    );
