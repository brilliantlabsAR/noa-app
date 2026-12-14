import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/tts_audio_service.dart';

final _log = Logger('LiveKitAgentTtsStreamer');

/// Manages streaming text deltas into on-device TTS for on-device agent speech.
///
/// Ensures single-flight stream lifecycle per voice turn:
/// - Coalesces segment rollovers without aborting active playback.
/// - Guarantees only one [speakStream] is initiated per turn.
/// - Safely closes the stream and tracks total synthesized samples.
/// - Provides fallback to [speak(completeText)] if streaming produces 0 samples.
class LiveKitAgentTtsStreamer {
  LiveKitAgentTtsStreamer({required this.ref});

  final Ref ref;

  StreamController<String>? _deltaController;
  Future<TtsSpeechHandle>? _speakFuture;
  String? _activeSegmentId;
  String lastCumulativeText = '';
  bool _hasHandledVoiceReply = false;
  Completer<int>? _finalizeCompleter;
  int _lastStreamingSamples = 0;
  bool _lastStreamCancelled = false;

  /// The user stopped the conversation: a reply still in flight must not be
  /// spoken. Survives [reset] (agent `thinking` resets the turn after a stop
  /// too); cleared by [allowReplyAudio] on the next user message or
  /// conversing entry.
  bool _replyAudioSuppressed = false;

  bool get hasHandledVoiceReply => _hasHandledVoiceReply;

  void suppressReplyAudio() {
    _replyAudioSuppressed = true;
  }

  void allowReplyAudio() {
    _replyAudioSuppressed = false;
  }

  bool get isStreaming => _speakFuture != null;
  bool get lastStreamCancelled => _lastStreamCancelled;
  String? get activeSegmentId => _activeSegmentId;

  void markVoiceReplyHandled() {
    _hasHandledVoiceReply = true;
  }

  void resetVoiceReplyHandled() {
    _hasHandledVoiceReply = false;
  }

  /// Initiates or attaches to the streaming TTS pipeline for [segmentId].
  void ensureStream(String segmentId) {
    if (_replyAudioSuppressed) {
      _log.fine(
        '[VAS_VOICE] reply audio suppressed (conversation stopped) — $segmentId',
      );
      return;
    }
    if (_activeSegmentId == segmentId && _deltaController != null) {
      return;
    }

    // Rollover check: LiveKit may roll segment ids while the cloud agent is speaking.
    // Keep the single open speakStream for the whole voice turn.
    if (_speakFuture != null && _deltaController != null) {
      if (_activeSegmentId != segmentId) {
        _log.fine(
          '[VAS_VOICE] segment rollover $_activeSegmentId → $segmentId (same speakStream)',
        );
      }
      _activeSegmentId = segmentId;
      _hasHandledVoiceReply = true;
      return;
    }

    // Never launch a second speakStream for the same voice turn.
    if (_hasHandledVoiceReply) {
      if (_deltaController != null && !_deltaController!.isClosed) {
        _activeSegmentId = segmentId;
        return;
      }
      _log.fine(
        '[VAS_VOICE] TTS already handled for this turn; skipping second stream for $segmentId',
      );
      return;
    }

    _finalizeCompleter = null;
    _lastStreamingSamples = 0;
    _hasHandledVoiceReply = true;
    _activeSegmentId = segmentId;
    _deltaController = StreamController<String>();

    _speakFuture = ref
        .read(ttsAudioServiceProvider.notifier)
        .speakStream(_deltaController!.stream);

    _log.info('[VAS_VOICE] Started speakStream from lk.transcription');
  }

  /// Adds a text delta to the active stream if still open.
  void addDelta(String deltaText) {
    if (deltaText.isNotEmpty) {
      _deltaController?.add(deltaText);
    }
  }

  /// If lk.chat arrives with more text than what was streamed, inject the tail.
  void injectTailIfNeeded(String completeText) {
    final last = lastCumulativeText;
    if (last.isEmpty || completeText.length <= last.length) {
      return;
    }
    if (!completeText.startsWith(last)) {
      return;
    }
    final tail = completeText.substring(last.length);
    if (tail.isNotEmpty) {
      _deltaController?.add(tail);
      lastCumulativeText = completeText;
    }
  }

  /// Closes the delta controller and waits for playback to finish.
  /// Returns the total samples played. Idempotent via single-flight completer.
  Future<int> finalize({bool settleCinematic = true}) async {
    if (_finalizeCompleter != null) {
      return _finalizeCompleter!.future;
    }
    final completer = Completer<int>();
    _finalizeCompleter = completer;

    final controller = _deltaController;
    _deltaController = null;
    final speakFuture = _speakFuture;
    _speakFuture = null;
    _activeSegmentId = null;

    if (controller != null && !controller.isClosed) {
      await controller.close();
    }

    var samplesPlayed = 0;
    if (speakFuture != null && ref.mounted) {
      try {
        final handle = await speakFuture;
        await handle.done;
        if (handle.isCancelled) {
          _lastStreamCancelled = true;
        }
        samplesPlayed = handle.totalSamples;
        _lastStreamingSamples = samplesPlayed;
        if (settleCinematic && ref.mounted) {
          final overlay = ref.read(chatOverlayNotifierProvider.notifier);
          overlay.settleLiveCinematicReply();
          overlay.scrubAgentThinkingOrphans();
        }
      } catch (e) {
        _log.warning('[VAS_VOICE] Streaming TTS finalize error: $e');
      }
    } else {
      samplesPlayed = _lastStreamingSamples;
    }

    if (!completer.isCompleted) {
      completer.complete(samplesPlayed);
    }
    return samplesPlayed;
  }

  /// Called when the cloud agent reaches 'listening'.
  /// Keeps the stream open if still actively playing out deltas.
  Future<void> onAgentListening() async {
    if (_speakFuture != null) {
      _log.fine(
        '[VAS_VOICE] agent listening — keeping speakStream open for tail/lk.chat',
      );
      return;
    }
    final controller = _deltaController;
    if (controller == null) {
      return;
    }
    _deltaController = null;
    if (!controller.isClosed) {
      await controller.close();
    }
  }

  /// Fallback to speak(completeText) if streaming produced 0 samples.
  Future<void> fallbackSpeakIfNeeded(String completeText) async {
    final samples = await finalize();
    if (_replyAudioSuppressed) {
      return;
    }
    if (_lastStreamCancelled) {
      _log.fine(
        '[VAS_VOICE] Streaming TTS was cancelled (e.g. barge-in) — skipping fallback speak',
      );
      return;
    }
    final coordPhase = ref.read(conversationCoordinatorProvider);
    if (coordPhase == ConversationPhase.userSpeaking) {
      _log.fine(
        '[VAS_VOICE] Conversation phase is ${coordPhase.name} — skipping fallback speak',
      );
      return;
    }
    if (samples == 0 && completeText.isNotEmpty && ref.mounted) {
      _log.warning(
        '[VAS_VOICE] Streaming TTS produced 0 samples for voice turn; '
        'falling back to speak(completeText)',
      );
      final tts = ref.read(ttsAudioServiceProvider.notifier);
      final handle = await tts.speak(completeText);
      await handle.done;
    }
  }

  /// Reset session state at turn start, on user message sent, or on wake word.
  void reset() {
    _activeSegmentId = null;
    _speakFuture = null;
    lastCumulativeText = '';
    _finalizeCompleter = null;
    _lastStreamingSamples = 0;
    _hasHandledVoiceReply = false;
    _lastStreamCancelled = false;
    final controller = _deltaController;
    _deltaController = null;
    if (controller != null && !controller.isClosed) {
      unawaited(controller.close());
    }
  }
}
