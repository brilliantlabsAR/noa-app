import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/services/tts_audio_service.dart';

/// Mute for overlay on-device TTS (an NPC's spoken lines in [npcTalkProvider]).
/// Driven by the header speaker button; muting stops what is playing.
class OverlaySpeechMuteController extends Notifier<bool> {
  @override
  bool build() => false;

  void setMuted(bool muted) {
    if (state == muted) {
      return;
    }
    state = muted;
    if (muted) {
      try {
        ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
      } catch (_) {}
    }
  }

  void toggle() {
    setMuted(!state);
  }
}

final overlaySpeechMuteProvider =
    NotifierProvider<OverlaySpeechMuteController, bool>(
      OverlaySpeechMuteController.new,
    );
