import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/features/ai_models/providers/model_registry_notifier.dart';
import 'package:noa/features/ai_models/providers/voice_language_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/voice/stt/streaming_whisper_transcriber.dart';

final _log = Logger('LiveNotePreview');

/// Display only: a Whisper stream beside a live Nemotron note.
///
/// Nemotron reports an utterance only after its pause (commit pause + ASR),
/// so on its own the note reads as blocks that land seconds after the words.
/// This paints Whisper's running text into the chat's live row while the
/// person speaks, exactly as the per-clip path did; the committed, labelled
/// turn then replaces that row ([commit]) and a fresh row starts for the
/// next utterance. Nothing here is published.
class LiveNotePreview {
  LiveNotePreview(this._ref);

  final Ref _ref;

  late final StreamingWhisperTranscriber _stream = StreamingWhisperTranscriber(
    ensureWhisperReady: () => _ref
        .read(modelRegistryProvider.notifier)
        .ensureWhisperReadyForInference(),
    language: () => _ref.read(currentVoiceLanguageProvider).whisperCode,
    isMounted: () => _ref.mounted,
  );

  static int _ordinal = 0;

  String? _liveId;
  bool _unavailable = false;

  /// Running text of the open row; [_textTaken] once [takeText] used it.
  String _text = '';
  bool _textTaken = false;

  bool get isActive => _liveId != null;

  /// Note went live: open the first preview row.
  void start() {
    if (!PipelineConfig.whisperStreamingEnabled ||
        !UserPrefs().notesLivePreview) {
      return;
    }
    _unavailable = false;
    _open();
  }

  void _open() {
    final liveId = 'note-live-${++_ordinal}';
    _liveId = liveId;
    _text = '';
    _textTaken = false;
    _stream.start(
      seed: const [],
      onText: (text) => _paint(liveId, text),
      onUnavailable: (reason) {
        _log.info('[NOTE_LIVE] preview off ($reason) — text at commit only');
        _unavailable = true;
        _endRow(liveId);
        if (_liveId == liveId) {
          _liveId = null;
        }
      },
    );
  }

  /// The note's mic audio (same samples the Nemotron stream gets).
  void onSamples(List<double> samples) {
    if (_liveId == null) {
      return;
    }
    _stream.onSamples(samples);
  }

  /// Nemotron committed an utterance: hand back this row's id so the turn
  /// replaces it, and open a fresh row for what is spoken next. Null when no
  /// preview row is open.
  String? commit() {
    final liveId = _liveId;
    if (liveId == null) {
      return null;
    }
    _stream.cancel();
    _liveId = null;
    if (!_unavailable) {
      _open();
    }
    return liveId;
  }

  /// The open row's text, once per row (null after that, or with no row or
  /// no words). For an utterance Nemotron returned without text: the caller
  /// publishes it as the turn, and that publish [commit]s this row.
  String? takeText() {
    if (_liveId == null || _textTaken) {
      return null;
    }
    final text = _text.trim();
    if (text.isEmpty) {
      return null;
    }
    _textTaken = true;
    return text;
  }

  /// Note over (or stream gone): drop the stream and any uncommitted row.
  void stop() {
    final liveId = _liveId;
    _liveId = null;
    _text = '';
    _stream.cancel();
    if (liveId != null) {
      _endRow(liveId);
    }
  }

  void _paint(String liveId, String text) {
    if (text.isEmpty || _liveId != liveId) {
      return;
    }
    _text = text;
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .updateCapturedSpeechLive(liveId, text);
    } catch (e) {
      _log.fine('[NOTE_LIVE] preview paint failed: $e');
    }
  }

  void _endRow(String liveId) {
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .endCapturedSpeechLive(liveId);
    } catch (e) {
      _log.fine('[NOTE_LIVE] preview row cleanup failed: $e');
    }
  }
}
