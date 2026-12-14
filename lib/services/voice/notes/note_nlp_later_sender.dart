import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/notes/note_nlp_later_queue.dart';

/// Sends one held note line; true when LiveKit took it.
typedef LaterLineTransmit = Future<bool> Function(
  LaterNoteLine line,
  Map<String, dynamic>? nlp,
);

/// Runs GLiNEREL on one held line (see [CapturedSpeechNlp.tag]).
typedef LaterLineTag = Future<CapturedSpeechNlpResult> Function(
  LaterNoteLine line,
  int queuedMs,
);

/// GLiNEREL for note lines: work held on disk ([NoteNlpLaterQueue]), tagged
/// and sent in capture order a few per tick, so the NPU is handed back
/// quickly.
///
/// - A line with an ID was already sent; only its tags wait ([mayTagNow]:
///   Immediate as soon as no conversation or Halo audio is on, Later when
///   idle). They go via [transmit] as a `user_nlp` item: the block, or
///   `nlp: null` when none can come (tags off, queue over its cap, or still
///   untagged after [giveUpAfter]). The server waits 10 min after the note's
///   last line and rebuilds on a later batch, so there is no rush.
/// - A line without an ID (an older build held the line itself) keeps the
///   old rule: it waits for an idle moment, but not for ever — after
///   [maxHold] (counted from when this sender started, for lines a killed
///   app left) or past the queue cap it goes without tags; out of Later
///   mode it goes at once, untagged.
/// - A line from another account (logout / switch) is dropped, never sent.
/// - Sending stops at the first line LiveKit does not take; its tags are kept
///   for the retry, so a room that is down does not re-run the model.
class NoteNlpLaterSender {
  NoteNlpLaterSender({
    required this.queue,
    required this.isIdle,
    required this.isModelReady,
    required this.isModelBusy,
    required this.isLaterMode,
    required this.currentOwner,
    required this.tag,
    required this.transmit,
    required this.onRecord,
    required this.onDepth,
    bool Function()? isWanted,
    bool Function()? mayTagNow,
    this.maxHold = const Duration(minutes: 15),
    this.giveUpAfter = const Duration(hours: 24),
    this.batchSize = 8,
    this.tickEvery = const Duration(seconds: 5),
    DateTime Function()? now,
  }) : isWanted = isWanted ?? (() => true),
       mayTagNow = mayTagNow ?? isIdle,
       _now = now ?? DateTime.now {
    _startedAt = _now();
  }

  static final _log = Logger('NoteNlpLaterSender');

  final NoteNlpLaterQueue queue;
  final bool Function() isIdle;
  final bool Function() isModelReady;

  /// Another GLiNEREL run holds the native slot.
  final bool Function() isModelBusy;
  final bool Function() isLaterMode;

  /// GLiNEREL may tag at all now (mode on, English, on-device speech).
  final bool Function() isWanted;

  /// The tags of an ID'd line may be computed now (depends on the mode).
  final bool Function() mayTagNow;

  /// The signed-in user now (lines of any other owner are dropped).
  final String? Function() currentOwner;
  final LaterLineTag tag;
  final LaterLineTransmit transmit;
  final void Function(GlinerelRunRecord record) onRecord;
  final void Function(int depth) onDepth;
  final Duration maxHold;

  /// An ID'd line still untagged this long goes as `nlp: null` (well inside
  /// the server's 7-day rebuild window).
  final Duration giveUpAfter;
  final int batchSize;
  final Duration tickEvery;
  final DateTime Function() _now;

  late final DateTime _startedAt;
  Timer? _timer;
  bool _draining = false;
  bool _disposed = false;

  /// Tags computed for the head line whose send did not go through yet.
  LaterNoteLine? _taggedLine;
  CapturedSpeechNlpResult? _taggedResult;

  /// Loads lines left from an earlier run (e.g. the app was killed) and
  /// starts sending them when idle.
  Future<void> start() async {
    await queue.load();
    if (_disposed) {
      return;
    }
    onDepth(queue.length);
    _kick();
  }

  /// Holds [line] on disk; it is sent by a later pass. False when it could
  /// not be saved (the caller sends it now).
  Future<bool> hold(LaterNoteLine line) async {
    final held = await queue.add(line);
    onDepth(queue.length);
    _kick();
    // Tags of a line already sent: Immediate tags now, not on the next tick.
    if (line.messageId != null) {
      unawaited(drainOnce());
    }
    return held;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
  }

  void _kick() {
    if (_disposed || queue.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(tickEvery, (_) => unawaited(drainOnce()));
  }

  /// One pass: up to [batchSize] lines. Visible for tests.
  Future<void> drainOnce() async {
    if (_draining || _disposed) {
      return;
    }
    _draining = true;
    try {
      for (var i = 0; i < batchSize && !_disposed; i++) {
        final next = queue.peek(1);
        if (next.isEmpty) {
          // Also after logout emptied it: the waiting count goes back to 0.
          onDepth(0);
          break;
        }
        final line = next.single;
        final owner = currentOwner();
        if (line.owner != null && line.owner != owner) {
          _log.warning('[NLP_LATER] line of another account dropped');
          await queue.removeSent(line);
          onDepth(queue.length);
          continue;
        }
        final send = await _prepare(line);
        if (send == null) {
          break;
        }
        // Cleared during the run (logout): never send the old user's line.
        final head = queue.peek(1);
        if (head.isEmpty || !identical(head.single, line)) {
          break;
        }
        if (!await transmit(line, send.block)) {
          _log.info('[NLP_LATER] LiveKit did not take the line — retry later');
          _taggedLine = line;
          _taggedResult = send;
          break;
        }
        _taggedLine = null;
        _taggedResult = null;
        onRecord(send.record);
        await queue.removeSent(line);
        onDepth(queue.length);
      }
    } finally {
      _draining = false;
      _kick();
    }
  }

  /// What to send for [line] now, or null to keep it for a later pass.
  Future<CapturedSpeechNlpResult?> _prepare(LaterNoteLine line) async {
    if (line.messageId != null) {
      return _prepareTags(line);
    }
    if (!isLaterMode()) {
      return _bare(line, 'mode is not Later');
    }
    if (identical(_taggedLine, line) && _taggedResult != null) {
      return _taggedResult;
    }
    final since = line.queuedAt.isAfter(_startedAt)
        ? line.queuedAt
        : _startedAt;
    final overdue = _now().difference(since) >= maxHold;
    final waitedMs = _now().difference(line.queuedAt).inMilliseconds;
    if (queue.overdue) {
      return _bare(line, 'later queue over ${queue.maxLines} lines');
    }
    if (!isIdle()) {
      return overdue
          ? _bare(line, 'held ${maxHold.inMinutes} min, never idle')
          : null;
    }
    if (!isModelReady()) {
      return overdue
          ? _bare(line, 'model not ready in ${maxHold.inMinutes} min')
          : null;
    }
    if (isModelBusy()) {
      return overdue
          ? _bare(line, 'model busy for ${maxHold.inMinutes} min')
          : null;
    }
    final result = await tag(line, waitedMs);
    if (result.block == null && result.retryable && !overdue) {
      return null;
    }
    return result;
  }

  /// Tags for an ID'd line (already sent), or null to keep it for later.
  Future<CapturedSpeechNlpResult?> _prepareTags(LaterNoteLine line) async {
    if (identical(_taggedLine, line) && _taggedResult != null) {
      return _taggedResult;
    }
    if (!isWanted()) {
      return _bare(line, 'tags off (mode or language) — nlp:null');
    }
    if (queue.overdue) {
      return _bare(line, 'queue over ${queue.maxLines} lines — nlp:null');
    }
    final since = line.queuedAt.isAfter(_startedAt)
        ? line.queuedAt
        : _startedAt;
    final giveUp = _now().difference(since) >= giveUpAfter;
    if (!mayTagNow() || !isModelReady() || isModelBusy()) {
      return giveUp
          ? _bare(line, 'untagged ${giveUpAfter.inHours} h — nlp:null')
          : null;
    }
    final result = await tag(
      line,
      _now().difference(line.queuedAt).inMilliseconds,
    );
    if (result.block == null && result.retryable && !giveUp) {
      return null;
    }
    return result;
  }

  CapturedSpeechNlpResult _bare(LaterNoteLine line, String reason) {
    return (
      block: null,
      record: GlinerelRunRecord(
        at: _now(),
        source: GlinerelSource.note,
        mode: CapturedSpeechNlpMode.later,
        chars: line.text.length,
        outcome: reason,
        queuedMs: _now().difference(line.queuedAt).inMilliseconds,
      ),
      retryable: false,
    );
  }
}
