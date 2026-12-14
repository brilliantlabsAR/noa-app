import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit/utterance_assembler.dart';

/// Pure delta extraction from cumulative [TranscriptionStreamReceiver] agent text.
///
/// Agent segments append; returns the suffix added since [previousCumulative].
String computeAgentTranscriptionDelta({
  required String previousCumulative,
  required String newCumulative,
}) {
  if (newCumulative.isEmpty) {
    return '';
  }
  if (previousCumulative.isEmpty) {
    return newCumulative;
  }
  if (newCumulative.length >= previousCumulative.length &&
      newCumulative.startsWith(previousCumulative)) {
    return newCumulative.substring(previousCumulative.length);
  }
  // Stream id changed — receiver replaced content; treat whole string as delta.
  return newCumulative;
}

/// Join Soniox/LiveKit user STT fragments within one open turn.
///
/// Same segment grows by replace; a new segment id appends so slow speech that
/// Soniox splits still paints one full blue bubble (not only the last scrap).
/// Join STT parts; REPLACE when new segment revises the same utterance.
String joinUserTranscriptParts({required String prefix, required String part}) {
  final a = prefix.trim();
  final b = part.trim();
  if (b.isEmpty) {
    return a;
  }
  if (a.isEmpty) {
    return b;
  }
  final aLower = a.toLowerCase();
  final bLower = b.toLowerCase();
  if (bLower.startsWith(aLower)) {
    return b;
  }
  if (aLower.endsWith(bLower)) {
    return a;
  }
  // Shared leading words ⇒ revision under new segment id — REPLACE, not APPEND.
  if (_leadingWordOverlapCount(a, b) >= 2) {
    return b;
  }
  final overlapWords = _overlappingTrailingWordCount(a, b);
  if (overlapWords > 0) {
    final bWords = b.split(RegExp(r'\s+'));
    final rest = bWords.sublist(overlapWords).join(' ').trim();
    if (rest.isEmpty) {
      return a;
    }
    return '$a $rest';
  }
  return '$a $b';
}

/// Shared leading words between [a] and [b] (case-insensitive).
int _leadingWordOverlapCount(String a, String b) {
  final aWords = a.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final bWords = b.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (aWords.isEmpty || bWords.isEmpty) {
    return 0;
  }
  final max = aWords.length < bWords.length ? aWords.length : bWords.length;
  var n = 0;
  for (; n < max; n++) {
    if (aWords[n].toLowerCase() != bWords[n].toLowerCase()) {
      break;
    }
  }
  return n;
}

/// Words shared by the end of [a] and the start of [b] (case-insensitive).
///
/// A single overlapping word counts only when it is long enough to be a real
/// speech fragment ("saying"), not "a" / "the" / "I".
int _overlappingTrailingWordCount(String a, String b) {
  final aWords = a.split(RegExp(r'\s+'));
  final bWords = b.split(RegExp(r'\s+'));
  if (aWords.isEmpty || bWords.isEmpty) {
    return 0;
  }
  final max = aWords.length < bWords.length ? aWords.length : bWords.length;
  for (var n = max; n >= 1; n--) {
    if (n == 1 && bWords.first.length < 5) {
      continue;
    }
    final aTail = aWords.sublist(aWords.length - n).join(' ').toLowerCase();
    final bHead = bWords.sublist(0, n).join(' ').toLowerCase();
    if (aTail == bHead) {
      return n;
    }
  }
  return 0;
}

/// Assembler cumulative text — replace stale UI, never join fragments.
String authoritativeCloudUserBubbleText({
  required String existingBubbleText,
  required String incoming,
  bool forceNewBubble = false,
}) {
  final next = incoming.trim();
  if (forceNewBubble || existingBubbleText.trim().isEmpty) {
    return next;
  }
  if (next.isEmpty) {
    return existingBubbleText.trim();
  }
  final existing = existingBubbleText.trim();
  if (next.startsWith(existing)) {
    return next;
  }
  if (existing.startsWith(next)) {
    return existing;
  }
  // New segment id / stream reset — assembler already merged prior segments.
  return next;
}

/// Text that should appear in the open user bubble after a new STT fragment.
///
/// Never shrinks a longer committed transcript when a later Soniox/LiveKit
/// segment is only the tail of the same utterance (agent-seal + segment reset).
String nextCloudUserBubbleText({
  required String existingBubbleText,
  required String incoming,
  bool forceNewBubble = false,
}) {
  final next = incoming.trim();
  if (forceNewBubble) {
    return next;
  }
  final existing = existingBubbleText.trim();
  if (existing.isEmpty) {
    return next;
  }
  if (next.isEmpty) {
    return existing;
  }
  if (next.startsWith(existing)) {
    return next;
  }
  if (existing.startsWith(next)) {
    return existing;
  }
  return joinUserTranscriptParts(prefix: existing, part: next);
}

/// Whether a quiet gap should start a new user bubble instead of joining.
///
/// Keeps mid-utterance Soniox id rollovers joined, but after a real pause
/// (or a shorter pause after sentence-final punctuation) opens a fresh bubble.
bool shouldBreakUserTranscriptJoin({
  required int gapMs,
  required String priorTurnText,
  int joinGapMs = 2000,
  int sentenceFinalGapMs = 1200,
}) {
  final prior = priorTurnText.trim();
  if (prior.isEmpty || gapMs < 0) {
    return false;
  }
  if (gapMs >= joinGapMs) {
    return true;
  }
  final last = prior[prior.length - 1];
  if ('.?!'.contains(last) && gapMs >= sentenceFinalGapMs) {
    return true;
  }
  return false;
}

/// Callbacks invoked by [VasTranscriptionStreamAdapter] for each transcription
/// event routed from LiveKit's [TranscriptionStreamReceiver].
abstract interface class VasTranscriptionStreamCallbacks {
  void onAgentTranscriptionUpdate({
    required String segmentId,
    required String cumulativeText,
    required String deltaText,
  });

  void onAgentTranscriptionSegmentEnd({
    required String segmentId,
    required String finalText,
  });

  void onUserTranscriptionUpdate({
    required String cumulativeText,
    bool isFinal = false,
    bool newBubble = false,
  });

  /// Cloud / hybrid sessions — debounced overlay path for agent text.
  void onCloudAgentTranscriptionUpdate({
    required String cumulativeText,
    required String segmentId,
    required bool isNewSegment,
  });
}

/// Wraps [TranscriptionStreamReceiver] and computes per-chunk deltas for
/// streaming on-device TTS + ASAP chat UI on full on-device VAS sessions.
final class VasTranscriptionStreamAdapter {
  VasTranscriptionStreamAdapter({
    required Room room,
    required VasTranscriptionStreamCallbacks callbacks,
    required bool Function() isFullOnDeviceVas,
    TranscriptionStreamReceiver? receiver,
  }) : _callbacks = callbacks,
       _isFullOnDeviceVas = isFullOnDeviceVas,
       _receiver = receiver ?? TranscriptionStreamReceiver(room: room) {
    _utterances = UtteranceAssembler(onUpdate: _onUtteranceUpdate);
  }

  static final _log = Logger('VasTranscriptionStreamAdapter');

  final VasTranscriptionStreamCallbacks _callbacks;
  final bool Function() _isFullOnDeviceVas;
  final TranscriptionStreamReceiver _receiver;
  late final UtteranceAssembler _utterances;

  StreamSubscription<ReceivedMessage>? _subscription;
  String? _activeAgentSegmentId;
  String _activeAgentCumulative = '';

  /// Last UI utterance id — change ⇒ new blue bubble.
  int? _lastUiUtteranceId;

  String _lastLoggedUserText = '';
  String _lastLoggedAgentCumulative = '';

  bool get isStarted => _subscription != null;

  /// Begin listening — registers the SDK's lk.transcription handler.
  void start() {
    if (_subscription != null) {
      return;
    }
    _log.info('[VAS_TRANS] Starting TranscriptionStreamReceiver');
    _subscription = _receiver.messages().listen(
      _onMessage,
      onError: (Object e, StackTrace st) {
        _log.warning('[VAS_TRANS] Stream error: $e', e, st);
      },
    );
  }

  /// Drop per-turn agent segment tracking without emitting a final.
  ///
  /// Used when the agent starts thinking / a new turn begins — finalizing here
  /// would re-paint the previous reply into the chat UI.
  void resetAgentSegment() {
    _activeAgentSegmentId = null;
    _activeAgentCumulative = '';
    _lastLoggedAgentCumulative = '';
  }

  /// Clear open user STT (wake/barge); late readers may still update lastCommitted.
  void resetUserTranscriptTurn() {
    _utterances.reset();
    _lastUiUtteranceId = null;
    _lastLoggedUserText = '';
  }

  /// Hybrid client `commit_turn` — next user STT must not join the prior bubble.
  void onUserTurnCommitted() {
    _utterances.onUserTurnCommitted();
    _lastUiUtteranceId = null;
  }

  /// Mirror `lk.agent.state` for utterance commit (rule 3a).
  void onAgentStateChanged(String? state) {
    _utterances.onAgentStateChanged(state);
  }

  /// Text-mode `lk.chat` reply opening (rule 3b).
  void onAgentChatTurnStarted() {
    _utterances.onAgentTurnStarted();
  }

  /// Called when lk.chat delivers the final agent message for the turn.
  void notifyChatFinalReceived() {
    _activeAgentSegmentId = null;
    _activeAgentCumulative = '';
  }

  void _onMessage(ReceivedMessage message) {
    final content = message.content;

    switch (content) {
      case AgentTranscript(:final text):
        _handleAgentTranscript(message.id, text);
      case UserTranscript(:final text):
        // fullOnDevice: Whisper owns the user bubble — ignore Soniox/user stream.
        // hybridListening: UtteranceAssembler (CLIENT_INTEGRATION §4).
        if (text.trim().isEmpty || _isFullOnDeviceVas()) {
          return;
        }
        _ingestUserTranscriptSegment(
          messageId: message.id,
          raw: text.trim(),
          isFinal: false,
        );
      case UserInput(:final text):
        if (text.trim().isEmpty || _isFullOnDeviceVas()) {
          return;
        }
        _ingestUserTranscriptSegment(
          messageId: message.id,
          raw: text.trim(),
          isFinal: true,
        );
    }
  }

  /// Hybrid: UtteranceAssembler ingest (no client silence timers).
  void _ingestUserTranscriptSegment({
    required String messageId,
    required String raw,
    required bool isFinal,
  }) {
    if (raw != _lastLoggedUserText) {
      _log.info(
        '[LK_TRANSCRIPT] RX user ${isFinal ? "final" : "interim"} '
        'id=$messageId text="$raw"',
      );
      _lastLoggedUserText = raw;
    }
    _utterances.onUserSegment(messageId, raw, isFinal: isFinal);
  }

  void _onUtteranceUpdate(UtteranceSnapshot u) {
    final newBubble = _lastUiUtteranceId == null || u.id != _lastUiUtteranceId;
    _lastUiUtteranceId = u.id;
    if (u.text.isEmpty && !u.committed) {
      return;
    }
    _log.info(
      '[LK_TRANSCRIPT] utterance id=${u.id} committed=${u.committed} '
      'newBubble=$newBubble text="${u.text}"',
    );
    _callbacks.onUserTranscriptionUpdate(
      cumulativeText: u.text,
      isFinal: u.committed,
      newBubble: newBubble,
    );
  }

  void _handleAgentTranscript(String segmentId, String cumulativeText) {
    final trimmed = cumulativeText.trim();
    if (trimmed.isEmpty) {
      return;
    }

    final isNewSegment =
        _activeAgentSegmentId == null || _activeAgentSegmentId != segmentId;
    if (isNewSegment) {
      _utterances.onAgentTurnStarted();
    }
    if (_activeAgentSegmentId != null && _activeAgentSegmentId != segmentId) {
      _finalizeActiveAgentSegment();
    }

    _activeAgentSegmentId = segmentId;

    final delta = computeAgentTranscriptionDelta(
      previousCumulative: _activeAgentCumulative,
      newCumulative: trimmed,
    );
    _activeAgentCumulative = trimmed;

    // Log when text grows (skip duplicate callbacks).
    if (trimmed != _lastLoggedAgentCumulative) {
      final isFirst =
          _lastLoggedAgentCumulative.isEmpty ||
          !trimmed.startsWith(_lastLoggedAgentCumulative);
      // INFO on first chunk / segment rollover; otherwise only every ~80 chars.
      final grewPlenty =
          trimmed.length - _lastLoggedAgentCumulative.length >= 80;
      if (isFirst || grewPlenty || delta.length >= 80) {
        _log.info(
          '[LK_TRANSCRIPT] RX agent stream '
          'id=$segmentId chars=${trimmed.length} text="$trimmed"',
        );
        _lastLoggedAgentCumulative = trimmed;
      } else {
        _log.fine(
          '[LK_TRANSCRIPT] RX agent stream '
          'id=$segmentId chars=${trimmed.length} delta="${delta.trim()}"',
        );
      }
    }

    if (_isFullOnDeviceVas()) {
      _callbacks.onAgentTranscriptionUpdate(
        segmentId: segmentId,
        cumulativeText: trimmed,
        deltaText: delta,
      );
      return;
    }

    _callbacks.onCloudAgentTranscriptionUpdate(
      cumulativeText: trimmed,
      segmentId: segmentId,
      isNewSegment: isNewSegment,
    );
  }

  void _finalizeActiveAgentSegment() {
    final segmentId = _activeAgentSegmentId;
    final finalText = _activeAgentCumulative.trim();
    if (segmentId == null || finalText.isEmpty) {
      _activeAgentSegmentId = null;
      _activeAgentCumulative = '';
      return;
    }
    if (kDebugMode) {
      _log.info(
        '[LK_TRANSCRIPT] RX agent final id=$segmentId text="$finalText"',
      );
    }
    _lastLoggedAgentCumulative = '';
    _callbacks.onAgentTranscriptionSegmentEnd(
      segmentId: segmentId,
      finalText: finalText,
    );
    _activeAgentSegmentId = null;
    _activeAgentCumulative = '';
  }

  Future<void> dispose() async {
    if (_activeAgentSegmentId != null) {
      _finalizeActiveAgentSegment();
    }
    _utterances.reset();
    _lastUiUtteranceId = null;
    await _subscription?.cancel();
    _subscription = null;
    await _receiver.dispose();
    _log.info('[VAS_TRANS] Disposed');
  }
}
