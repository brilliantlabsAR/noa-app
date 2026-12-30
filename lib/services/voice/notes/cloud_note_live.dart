import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/constants/speaker_segmentation_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/speaker_id/services/speaker_id_service.dart';
import 'package:noa/services/agent_rpc_client.dart';
import 'package:noa/services/voice/notes/cloud_note_lines.dart';
import 'package:noa/services/voice/notes/cloud_note_owner_voice.dart';

final _log = Logger('CloudNoteLive');

/// Live words and speakers of a hybrid note.
///
/// The note's audio goes to the agent as always. When asked, the agent also
/// sends the words back while they are spoken. They are only shown: the agent
/// stores the note itself, so nothing here is published. An agent without this
/// leaves the note as it was, with no words on screen.
class CloudNoteLive {
  CloudNoteLive(this._ref);

  final Ref _ref;

  static int _ordinal = 0;

  /// How long a closed note waits for its first words before it counts as
  /// empty. The agent finishes within about 3 s.
  static const Duration _lastWordsTimeout = Duration(seconds: 4);

  CloudNote? _open;

  /// Closed notes whose last message is still on its way.
  final Map<String, CloudNote> _closing = {};

  AgentRpcClient get _rpc => _ref.read(agentRpcClientProvider.notifier);

  /// Note opened: ask the agent for its words.
  void begin() {
    final id = 'note-${DateTime.now().millisecondsSinceEpoch}-${++_ordinal}';
    _open = CloudNote(
      id: id,
      overlay: () => _ref.read(chatOverlayNotifierProvider.notifier),
      voice: CloudNoteOwnerVoice(score: _scoreOwner, threshold: _threshold()),
    );
    unawaited(_rpc.startLiveNote(id, onReply: _onReply));
  }

  void addSamples(List<double> samples) {
    _open?.voice.addSamples(samples);
  }

  /// Note closed. [tellAgent] false when `set_attention(conversing)` follows
  /// at once and ends it. Null when the note had no live words to wait for;
  /// otherwise completes with whether anyone spoke.
  Future<bool>? finish({required bool tellAgent}) {
    final note = _open;
    if (note == null) {
      return null;
    }
    _open = null;
    note.close();
    _rpc.clearLiveNote();
    if (tellAgent) {
      unawaited(_endOnAgent());
    }
    if (!note.started) {
      return null;
    }
    _closing[note.id] = note;
    return note.heardWords
        .timeout(_lastWordsTimeout, onTimeout: () => false)
        .whenComplete(() => _closing.remove(note.id));
  }

  Future<void> _endOnAgent() async {
    final lk = _ref.read(liveKitControllerProvider.notifier);
    // The last mic packets first: the agent sorts audio by arrival.
    await lk.flushUserAudioReliable(reason: 'note_end');
    if (!_ref.mounted) {
      return;
    }
    if (_ref.read(liveKitControllerProvider).sessionPhase ==
        SessionPhase.capturing) {
      await _rpc.resendCapturing();
    }
  }

  void _onReply(String noteId, {required bool granted}) {
    final note = _open;
    if (note == null || note.id != noteId || !_ref.mounted) {
      return;
    }
    _log.info('[NOTE_CLOUD] live words ${granted ? 'on' : 'not available'}');
    if (granted) {
      note.onGranted(_ref.read(liveKitControllerProvider).agent?.identity);
    }
  }

  /// Returns true when the daily limit cut the open note short: the caller
  /// ends the note, which would otherwise keep recording past the limit.
  bool onMessage(String raw) {
    final message = CloudNoteMessage.parse(raw);
    if (message == null) {
      return false;
    }
    final open = _open;
    final note = open?.id == message.noteId ? open : _closing[message.noteId];
    if (note == null) {
      return false;
    }
    note.onMessage(message);
    final reason = message.endedReason;
    if (reason == null) {
      return false;
    }
    _log.info('[NOTE_CLOUD] live words ended ($reason)');
    // A conversation ends the words too, and then nothing was cut short.
    if (!identical(note, open) ||
        _ref.read(liveKitControllerProvider).sessionPhase !=
            SessionPhase.capturing) {
      return false;
    }
    if (reason == 'quota_exceeded') {
      return true;
    }
    showAppToast('Live words stopped. Your note is still being recorded.');
    return false;
  }

  double _threshold() =>
      SpeakerSegmentationConstants.userMatchThresholdForSession(
        glasslessPhone:
            _ref.read(glasslessModeNotifierProvider) &&
            _ref.read(liveKitControllerProvider).device == null,
      );

  Future<double?> _scoreOwner(List<double> clip) async {
    if (!_ref.mounted) {
      return null;
    }
    final speaker = _ref.read(speakerIdNotifierProvider.notifier);
    final enrolled = speaker.service.enrolledEmbedding;
    if (enrolled == null) {
      return null;
    }
    final voice = await speaker.embed(clip);
    if (voice == null) {
      return null;
    }
    final score = SpeakerIdService.cosineSimilarity(voice, enrolled);
    _log.info('[NOTE_CLOUD] voice match ${score.toStringAsFixed(2)}');
    return score;
  }
}

/// One hybrid note's rows in the chat list.
class CloudNote {
  CloudNote({required this.id, required this.overlay, required this.voice});

  final String id;
  final ChatOverlayNotifier Function() overlay;
  final CloudNoteOwnerVoice voice;

  final Completer<bool> _heard = Completer<bool>();

  /// Live rows on screen, one per unfinished line, oldest first.
  final List<String> _openRows = [];
  int _rowOrdinal = 0;

  bool _started = false;
  bool _closed = false;

  /// The agent whose clock and speaker numbers are in use; a new agent (or a
  /// restarted transcript) begins both again.
  String? _agent;
  bool _streaming = false;

  /// Added to the agent's numbers, so a voice after a restart never takes
  /// the name of someone already in the list.
  int _speakerBase = 0;
  int _highestSpeaker = 0;
  int? _owner;

  /// The agent sends (or sent) words for this note.
  bool get started => _started;

  /// True at the first words; false when the transcript ends without any.
  Future<bool> get heardWords => _heard.future;

  /// The agent said yes. The same agent said yes again when a retry repeated
  /// the request, and then nothing restarts.
  void onGranted(String? agent) {
    if (_streaming && agent == _agent) {
      return;
    }
    if (!_started) {
      overlay().clearForNoteTakingTransition();
    }
    _started = true;
    _streaming = true;
    _agent = agent;
    _speakerBase = _highestSpeaker;
    _owner = null;
    voice.startClock();
  }

  /// The chat list now belongs to the conversation: draw nothing more.
  void close() {
    _closed = true;
  }

  void onMessage(CloudNoteMessage message) {
    if (!_started) {
      return;
    }
    if (message.finals.isNotEmpty || message.interim.isNotEmpty) {
      _setHeard(true);
    }
    if (message.endedReason != null) {
      _streaming = false;
      voice.stop();
      _setHeard(false);
    }
    if (_closed) {
      return;
    }
    for (final line in message.finals) {
      final rowId = _openRows.isEmpty ? _newRowId() : _openRows.removeAt(0);
      final speaker = _number(line);
      overlay().addCapturedSpeechTurn(
        speakerName: _name(speaker) ?? 'Unknown',
        text: line.text,
        liveId: rowId,
      );
      overlay().endCapturedSpeechLive(rowId);
      if (speaker != null) {
        unawaited(_matchOwner(speaker, line));
      }
    }
    for (var i = 0; i < message.interim.length; i++) {
      if (i == _openRows.length) {
        _openRows.add(_newRowId());
      }
      final line = message.interim[i];
      overlay().updateCapturedSpeechLive(
        _openRows[i],
        line.text,
        speakerName: _name(_number(line)),
      );
    }
    while (_openRows.length > message.interim.length) {
      overlay().endCapturedSpeechLive(_openRows.removeLast());
    }
  }

  Future<void> _matchOwner(int speaker, CloudNoteLine line) async {
    final agent = _agent;
    final owner = await voice.addLine(speaker, line.startMs, line.endMs);
    if (_closed || agent != _agent || owner == _owner) {
      return;
    }
    final previous = _owner;
    _owner = owner;
    if (previous != null) {
      overlay().renameCapturedSpeaker(
        ChatConstants.captureSpeakerYouLabel,
        'Person $previous',
      );
    }
    if (owner != null) {
      overlay().renameCapturedSpeaker(
        'Person $owner',
        ChatConstants.captureSpeakerYouLabel,
      );
    }
  }

  int? _number(CloudNoteLine line) {
    final speaker = line.speaker;
    if (speaker == null) {
      return null;
    }
    final number = _speakerBase + speaker;
    if (number > _highestSpeaker) {
      _highestSpeaker = number;
    }
    return number;
  }

  String? _name(int? speaker) {
    if (speaker == null) {
      return null;
    }
    return speaker == _owner
        ? ChatConstants.captureSpeakerYouLabel
        : 'Person $speaker';
  }

  String _newRowId() => '$id-${_rowOrdinal++}';

  void _setHeard(bool words) {
    if (!_heard.isCompleted) {
      _heard.complete(words);
    }
  }
}

final cloudNoteLiveProvider = Provider<CloudNoteLive>(CloudNoteLive.new);
