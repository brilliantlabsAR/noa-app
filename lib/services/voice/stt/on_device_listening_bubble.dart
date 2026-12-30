import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/voice/conversation_captions.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

/// The one path on-device STT uses to drive the user's live transcript in the
/// chat overlay, whatever produces the text (live stream or whole-clip Whisper).
///
/// Conversing: begin → update (interim) → finalize (sent text) or cancel.
/// Full on-device only — hybrid's cloud transcript has its own assembler.
/// Memory capture: one live row per clip ([updateCapture] / [endCapture]).
class OnDeviceListeningBubble {
  OnDeviceListeningBubble({required this._ref, required this._mode});

  static final _log = Logger('STT');

  final Ref _ref;
  final VoiceSessionMode Function() _mode;

  bool get _conversingOnDevice =>
      _ref.mounted && _mode() == VoiceSessionMode.fullOnDevice;

  /// Listening… placeholder while PCM accumulates.
  void begin() {
    if (!_conversingOnDevice) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .beginOnDeviceUserListening();
    } catch (_) {}
  }

  /// Interim text into the open Listening… row.
  /// `painted` / `unchanged` / `no-row`, or `skipped` outside full on-device.
  String update(String text) {
    if (!_conversingOnDevice) {
      return 'skipped';
    }
    _ref.read(conversationCaptionsProvider).onUserWords(text);
    try {
      return _ref
          .read(chatOverlayNotifierProvider.notifier)
          .updateOnDeviceUserListeningInterim(text);
    } catch (e) {
      _log.fine('[STT] Live bubble update failed: $e');
      return 'error';
    }
  }

  /// Lock Listening… to the final text before the LiveKit TX round-trip.
  void finalize(String text) {
    if (!_conversingOnDevice) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .finalizeOnDeviceUserListening(text);
    } catch (_) {}
  }

  /// Turn abandoned without sending: remove the row, text included, so an
  /// unsent message never looks sent.
  void cancel({String reason = 'stt_cancel'}) {
    if (!_conversingOnDevice) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .discardOnDeviceUserListening(reason: reason);
    } catch (_) {}
  }

  /// Memory capture: the clip's running transcript.
  void updateCapture(String liveId, String text) {
    if (!_ref.mounted) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .updateCapturedSpeechLive(liveId, text);
    } catch (_) {}
  }

  /// Memory capture: the clip was abandoned or published.
  void endCapture(String? liveId) {
    if (liveId == null || !_ref.mounted) {
      return;
    }
    try {
      _ref
          .read(chatOverlayNotifierProvider.notifier)
          .endCapturedSpeechLive(liveId);
    } catch (_) {}
  }
}
