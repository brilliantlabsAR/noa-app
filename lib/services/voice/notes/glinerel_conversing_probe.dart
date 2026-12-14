import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_conversation_wire.dart';
import 'package:noa/services/voice/notes/glinerel_idle.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';

/// GLiNEREL on conversation turns (your words and Noa's replies), sent to
/// Narrative as `user_nlp` batches (server NLP contract, §9).
///
/// - A turn with an ID (yours from `lk.chat`, Noa's from `noa.reply_id`) is
///   tagged and becomes one batch item: its block, or `nlp: null` only when
///   nothing can come (not English, mode off, or still untagged
///   [giveUpAfter] after the conversation's last line), so the server stops
///   waiting. Without an ID it is only measured.
/// - Immediate: runs as soon as the turn is out, but never while Noa speaks
///   (phone or Halo). Later: runs while the phone is idle, and in the quiet
///   gaps of an open conversation ([GlinerelIdle.conversationGap]).
/// - Waits count from the conversation's last line, like the server's own
///   wait (`NLP_BATCH_WAIT_SECONDS` after last activity): a long
///   conversation keeps every turn. Tags sent after the server built the
///   graph still count — a late batch rebuilds it.
/// - Note lines come first: while Later-mode notes wait, turns wait.
/// - A batch LiveKit did not take is kept and sent with the next turn or when
///   LiveKit is back. Not on disk: a killed app loses only tags — the server
///   waits up to 10 min, then uses spaCy.
class GlinerelConversingProbe {
  GlinerelConversingProbe(this._ref, {Future<bool> Function(String)? send})
    : _send = send;

  static final _log = Logger('GlinerelConversingProbe');

  /// At most this many turns wait to be tagged; older ones are dropped (an
  /// ID'd one goes as `nlp: null`). Short text in memory: a few hundred KB.
  static const int maxHeld = 500;

  /// Tag items not sent yet (room down); oldest dropped past this.
  static const int maxPending = 1024;

  /// Tags should reach the server within this after the conversation's last
  /// line (its wait ends at 10 min). Past it, a slow or busy turn is no
  /// longer retried on the next tick ahead of the others.
  static const Duration maxWait = Duration(minutes: 9);

  /// A turn still untagged this long after the conversation's last line goes
  /// as `nlp: null` (the model never became usable). Until then a late tag
  /// still rebuilds the server's graph (lines from the last 7 days).
  static const Duration giveUpAfter = Duration(hours: 24);
  static const Duration _tickEvery = Duration(seconds: 2);

  final Ref _ref;
  final Future<bool> Function(String body)? _send;

  final List<
    ({String text, GlinerelSource source, DateTime at, String? messageId})
  >
  _held = [];
  final List<GlinerelBatchItem> _pending = [];
  Timer? _timer;
  bool _draining = false;
  bool _disposed = false;

  /// The agent sends Noa's reply IDs: the ID-less segment-end measurement is
  /// then skipped, so a reply is not tagged twice.
  bool _agentSendsReplyIds = false;

  /// When the latest conversation turn came in; every wait counts from it.
  DateTime? _lastTurnAt;

  Duration get _sinceLastTurn => _lastTurnAt == null
      ? Duration.zero
      : DateTime.now().difference(_lastTurnAt!);

  /// A conversation turn's final text, exactly as sent / pushed to Narrative.
  /// Call only in full on-device mode. [messageId]: the line's ID (batched);
  /// [measureOnlyFallback]: Noa's segment end, used only until the agent
  /// sends reply IDs.
  void onTurn(
    String text,
    GlinerelSource source, {
    String? messageId,
    bool measureOnlyFallback = false,
  }) {
    if (_disposed || text.trim().isEmpty) {
      return;
    }
    final id = GlinerelConversationWire.isValidId(messageId) ? messageId : null;
    if (id != null && source == GlinerelSource.conversingNoa) {
      _agentSendsReplyIds = true;
    }
    if (measureOnlyFallback && _agentSendsReplyIds) {
      return;
    }
    if (!CapturedSpeechNlp.isWanted) {
      if (id != null) {
        _queueItem((messageId: id, text: text, nlp: null));
        unawaited(_drain());
      }
      return;
    }
    _lastTurnAt = DateTime.now();
    _held.add((text: text, source: source, at: _lastTurnAt!, messageId: id));
    while (_held.length > maxHeld) {
      _release(_held.removeAt(0));
    }
    unawaited(_drain());
  }

  /// A line ID this session cannot tag (not full on-device): the server is
  /// told not to wait for it.
  void skip(String? messageId, String text) {
    if (_disposed || !GlinerelConversationWire.isValidId(messageId)) {
      return;
    }
    _agentSendsReplyIds = true;
    _queueItem((messageId: messageId!, text: text, nlp: null));
    unawaited(_drain());
  }

  /// LiveKit is back: send the items held while it was down.
  void flushPending() {
    if (_pending.isNotEmpty) {
      unawaited(_drain());
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _held.clear();
    _pending.clear();
  }

  /// Logout: turns and tags of the user who left are never sent in the next
  /// user's room.
  void clearForLogout() {
    _timer?.cancel();
    _timer = null;
    _held.clear();
    _pending.clear();
    _agentSendsReplyIds = false;
    _lastTurnAt = null;
  }

  /// A held turn that will not be tagged: an ID'd one goes as `nlp: null`.
  void _release(
    ({String text, GlinerelSource source, DateTime at, String? messageId}) turn,
  ) {
    final id = turn.messageId;
    if (id != null) {
      _queueItem((messageId: id, text: turn.text, nlp: null));
    }
  }

  void _queueItem(GlinerelBatchItem item) {
    _pending.add(item);
    while (_pending.length > maxPending) {
      _pending.removeAt(0);
    }
  }

  bool _mayRun(CapturedSpeechNlpMode mode) {
    if (!_ref.mounted || CapturedSpeechNlp.laterNotesWaiting > 0) {
      return false;
    }
    if (mode == CapturedSpeechNlpMode.immediate) {
      return !GlinerelIdle.haloAudioOn() && !GlinerelIdle.noaSpeaking(_ref);
    }
    return GlinerelIdle.check(_ref) || GlinerelIdle.conversationGap(_ref);
  }

  /// The timer only runs while turns wait to be tagged. Items not sent are
  /// sent with the next turn or when LiveKit is back ([flushPending]).
  void _schedule() {
    if (_disposed) {
      return;
    }
    if (_held.isEmpty) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(_tickEvery, (_) => unawaited(_drain()));
  }

  Future<void> _drain() async {
    if (_draining || _disposed) {
      return;
    }
    _draining = true;
    try {
      final mode = CapturedSpeechNlp.mode;
      if (!CapturedSpeechNlp.isWanted) {
        // Mode turned off (or Developer Mode): nothing more is tagged.
        for (final turn in _held) {
          _release(turn);
        }
        _held.clear();
      }
      // Still untagged long after the conversation went quiet: the model
      // never became usable, stop the server waiting for them.
      if (_sinceLastTurn >= giveUpAfter) {
        for (final turn in _held) {
          _release(turn);
        }
        _held.clear();
      }
      while (_held.isNotEmpty && !_disposed && _mayRun(mode)) {
        final turn = _held.first;
        final waited = DateTime.now().difference(turn.at);
        final id = turn.messageId;
        final result = await _tag(turn, mode, waited);
        if (result == null) {
          break;
        }
        // Logout or an overflow drop while it ran: that turn is handled.
        if (_disposed || _held.isEmpty || _held.first != turn) {
          continue;
        }
        if (id != null && result.block == null && result.retryable) {
          if (_sinceLastTurn < maxWait) {
            // Busy / not ready / too slow: same turn again on the next tick.
            break;
          }
          // Late already: keep it for a later pass, behind the others.
          _held
            ..removeAt(0)
            ..add(turn);
          if (_ref.mounted) {
            _ref
                .read(glinerelLatencyTrackerProvider.notifier)
                .record(result.record);
          }
          break;
        }
        _held.removeAt(0);
        if (_ref.mounted) {
          _ref
              .read(glinerelLatencyTrackerProvider.notifier)
              .record(result.record);
        }
        if (id != null) {
          _queueItem((messageId: id, text: turn.text, nlp: result.block));
        }
      }
      await _flush();
    } finally {
      _draining = false;
      _schedule();
    }
  }

  Future<CapturedSpeechNlpResult?> _tag(
    ({String text, GlinerelSource source, DateTime at, String? messageId}) turn,
    CapturedSpeechNlpMode mode,
    Duration waited,
  ) async {
    if (!_ref.mounted) {
      return null;
    }
    final ready = _ref
        .read(modelRegistryProvider.notifier)
        .statusOf(ModelId.glinerel)
        .isReady;
    return CapturedSpeechNlp.shared.tag(
      turn.text,
      source: turn.source,
      mode: mode,
      modelReady: ready,
      limit: CapturedSpeechNlp.laterTimeLimit,
      queuedMs: waited.inMilliseconds > 0 ? waited.inMilliseconds : null,
      taggedOutcome: turn.messageId != null
          ? 'tagged (sent in batch)'
          : 'measured (no ID, not sent)',
    );
  }

  /// Sends pending items, up to 256 per batch, oldest first. Stops at the
  /// first batch LiveKit does not take (kept for the next tick).
  Future<void> _flush() async {
    while (_pending.isNotEmpty && !_disposed) {
      final count = _pending.length < GlinerelConversationWire.maxBatchItems
          ? _pending.length
          : GlinerelConversationWire.maxBatchItems;
      final items = _pending.sublist(0, count);
      final body = GlinerelConversationWire.batchBody(items);
      if (!await _sendBody(body)) {
        _log.info('[NLP_CONV] batch not taken — ${_pending.length} kept');
        return;
      }
      // The list may have changed during the send (logout, overflow trim).
      for (final item in items) {
        _pending.remove(item);
      }
      _log.info('[NLP_CONV] user_nlp batch sent ($count items)');
    }
  }

  Future<bool> _sendBody(String body) async {
    final send = _send;
    if (send != null) {
      return send(body);
    }
    if (!_ref.mounted) {
      return false;
    }
    return _ref
        .read(liveKitControllerProvider.notifier)
        .sendTextStream(topic: GlinerelConversationWire.batchTopic, text: body);
  }
}

final glinerelConversingProbeProvider = Provider<GlinerelConversingProbe>((
  ref,
) {
  final probe = GlinerelConversingProbe(ref);
  ref.onDispose(probe.dispose);
  return probe;
});
