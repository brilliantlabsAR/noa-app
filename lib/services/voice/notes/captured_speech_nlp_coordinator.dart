import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';
import 'package:noa/services/voice/notes/glinerel_conversation_wire.dart';
import 'package:noa/services/voice/notes/glinerel_idle.dart';
import 'package:noa/services/voice/notes/glinerel_latency_tracker.dart';
import 'package:noa/services/voice/notes/note_nlp_later_queue.dart';
import 'package:noa/services/voice/notes/note_nlp_later_sender.dart';

/// GLiNEREL for note lines, both modes, behind the publisher
/// (server NLP contract, §9, the batch path):
///
/// - The line is sent at once with a `client_message_id` and
///   `nlp_expected: true` ([queueTags]); only its tag work is held on disk.
/// - Immediate tags it as soon as no conversation or Halo audio is on;
///   Later when the phone is idle ([NoteNlpLaterSender]). The tags go in a
///   `user_nlp` batch naming that ID, or `nlp: null` when none can come.
/// - The server waits 10 min after the note's last line and rebuilds on a
///   later batch, so the words are on the server at once, a killed app only
///   delays tags (the file is still there on the next start), and a long
///   note keeps every line's tags.
/// - Lines an older build held themselves (no ID) still go out the old way.
///
/// Every outcome goes to the Dev Tools latency panel. A lost native slot
/// marks the registry model failed and a background start brings it back.
class CapturedSpeechNlpCoordinator {
  CapturedSpeechNlpCoordinator(
    this._ref, {
    required LaterLineTransmit transmit,
  }) {
    _later = NoteNlpLaterSender(
      queue: NoteNlpLaterQueue(),
      isIdle: () => _ref.mounted && GlinerelIdle.check(_ref),
      isModelReady: _modelReady,
      isModelBusy: () => _nlp.isRunning,
      isLaterMode: () => CapturedSpeechNlp.mode == CapturedSpeechNlpMode.later,
      isWanted: () => CapturedSpeechNlp.isWanted,
      mayTagNow: _mayTagNow,
      currentOwner: () => UserPrefs().getCachedUserIdSync(),
      tag: (line, waitedMs) => _nlp.tag(
        line.text,
        source: GlinerelSource.note,
        mode: CapturedSpeechNlp.mode,
        modelReady: _modelReady(),
        limit: CapturedSpeechNlp.laterTimeLimit,
        queuedMs: waitedMs,
        onModelGone: _onModelGone,
      ),
      transmit: (line, nlp) {
        final id = line.messageId;
        return id == null ? transmit(line, nlp) : _sendTags(id, line.text, nlp);
      },
      onRecord: _record,
      onDepth: (depth) {
        CapturedSpeechNlp.laterNotesWaiting = depth;
        if (_ref.mounted) {
          _ref
              .read(glinerelLatencyTrackerProvider.notifier)
              .setLaterQueueDepth(depth);
        }
      },
    );
  }

  static final _log = Logger('CapturedSpeechNlpCoordinator');

  final Ref _ref;
  final CapturedSpeechNlp _nlp = CapturedSpeechNlp.shared;
  late final NoteNlpLaterSender _later;

  /// Sends lines a killed app left on disk, once idle.
  Future<void> start() => _later.start();

  void dispose() => _later.dispose();

  bool _modelReady() {
    if (!_ref.mounted) {
      return false;
    }
    return _ref
        .read(modelRegistryProvider.notifier)
        .statusOf(ModelId.glinerel)
        .isReady;
  }

  /// A note line about to be sent: when GLiNEREL is on, its tag work is
  /// saved and the ID it must carry is returned (send it with
  /// `nlp_expected: true`). Null → send the line as today, no ID: GLiNEREL is
  /// off, not English, or the work could not be saved.
  Future<String?> queueTags({
    required String text,
    required DateTime captureTimestamp,
    required String device,
    required String? speaker,
  }) async {
    if (!CapturedSpeechNlp.isWanted || text.trim().isEmpty) {
      return null;
    }
    final id = GlinerelConversationWire.newId();
    final held = await _later.hold(
      LaterNoteLine(
        text: text,
        captureTimestamp: captureTimestamp,
        queuedAt: DateTime.now(),
        device: device,
        speaker: speaker,
        owner: UserPrefs().getCachedUserIdSync(),
        messageId: id,
      ),
    );
    return held ? id : null;
  }

  /// Immediate tags while no conversation or Halo audio is on; Later only
  /// when the phone is idle.
  bool _mayTagNow() {
    if (!_ref.mounted) {
      return false;
    }
    if (CapturedSpeechNlp.mode == CapturedSpeechNlpMode.immediate) {
      return !GlinerelIdle.voiceBusy(_ref);
    }
    return GlinerelIdle.check(_ref);
  }

  /// One `user_nlp` item for a note line sent earlier; true when LiveKit
  /// took it.
  Future<bool> _sendTags(
    String messageId,
    String text,
    Map<String, dynamic>? nlp,
  ) async {
    if (!_ref.mounted) {
      return false;
    }
    final body = GlinerelConversationWire.batchBody([
      (messageId: messageId, text: text, nlp: nlp),
    ]);
    final ok = await _ref
        .read(liveKitControllerProvider.notifier)
        .sendTextStream(topic: GlinerelConversationWire.batchTopic, text: body);
    if (ok) {
      _log.info(
        '[NLP_LATER] note tags sent (${nlp == null ? 'nlp:null' : 'block'})',
      );
    }
    return ok;
  }

  void _record(GlinerelRunRecord record) {
    if (_ref.mounted) {
      _ref.read(glinerelLatencyTrackerProvider.notifier).record(record);
    }
  }

  void _onModelGone(Object error) {
    if (!_ref.mounted) {
      return;
    }
    final registry = _ref.read(modelRegistryProvider.notifier);
    // Not the raw "Unknown model" error: that makes the registry restart the
    // slot at once, which could be mid-note. Failed → a background start
    // after any other native start (one at a time).
    registry.markInferenceFailure(
      ModelId.glinerel,
      StateError('GLiNEREL native slot gone'),
    );
    unawaited(
      VasModelLoadSequence.retryGlinerelInBackground(
        registry: registry,
        logTag: 'GLINEREL',
      ),
    );
  }
}
