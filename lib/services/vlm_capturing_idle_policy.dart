import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/vas/vas_public_state.dart';

/// When VLM / Gemma may run without fighting the voice NPU.
///
/// CLIP may still score every capture (small, no Whisper teardown).
/// Captions and Gemma embeddings wait until capturing-idle — same idea as
/// the pending caption-embed queue.
abstract final class VlmCapturingIdlePolicy {
  VlmCapturingIdlePolicy._();

  /// Follow-up window after TTS — still a live conversation.
  static bool isConversationOpen({
    required ConversationPhase phase,
    required VoiceActivityPhase vasPhase,
  }) {
    if (vasPhase == VoiceActivityPhase.conversing) {
      return true;
    }
    switch (phase) {
      case ConversationPhase.idle:
      case ConversationPhase.timedOut:
        return false;
      case ConversationPhase.awaitingAgent:
      case ConversationPhase.awaitingUserSpeech:
      case ConversationPhase.agentSpeaking:
      case ConversationPhase.postResponse:
      case ConversationPhase.userSpeaking:
        return true;
    }
  }

  /// VLM caption + Gemma embed only: Say-Hey-Noa capturing, no open turn.
  ///
  /// VAD / wake-word keep running during captions. Plain speech onset does not
  /// block: it is usually the user talking to someone else, and each cancel
  /// cost a Whisper unload + VLM reload (field: 5–7 thrash cycles per frame).
  /// Real voice intent (wake word, Halo button, standby wake) preempts vision
  /// explicitly via `VisionLanguageService.preemptForVoice`.
  ///
  /// [noteTakingActive] gates the whole ambient memory session, not just the
  /// current utterance: the STT rotates mid-session, and [sttHoldingWhisper]
  /// goes false in that gap. Captioning there unloads Whisper out from under a
  /// live capture, so the rest of the session is never transcribed.
  ///
  /// It yields to [deviceStandby] like the other voice guards. The hold's
  /// hangover is counted off incoming mic frames, so a session that is still
  /// held when the glasses sleep never clears itself — honouring it during
  /// standby would block the drain window for good.
  static bool canRunHeavyVision({
    required ConversationPhase phase,
    required VoiceActivityPhase vasPhase,
    required bool ttsOrTxBlocking,
    required bool sttHoldingWhisper,
    bool deviceStandby = false,
    bool noteTakingActive = false,
  }) {
    if (ttsOrTxBlocking) {
      return false;
    }
    if (noteTakingActive && !deviceStandby) {
      return false;
    }
    if (sttHoldingWhisper && !deviceStandby) {
      return false;
    }
    if (isConversationOpen(phase: phase, vasPhase: vasPhase)) {
      return false;
    }
    if (deviceStandby) {
      return phase == ConversationPhase.idle ||
          phase == ConversationPhase.timedOut;
    }
    if (vasPhase != VoiceActivityPhase.listening &&
        vasPhase != VoiceActivityPhase.ready &&
        vasPhase != VoiceActivityPhase.inactive) {
      return false;
    }
    return phase == ConversationPhase.idle ||
        phase == ConversationPhase.timedOut;
  }

  /// Gemma caption embed: same gate as [canRunHeavyVision] (neither pauses on
  /// plain speech onset; a real wake word preempts explicitly).
  static bool canRunGemmaEmbed({
    required ConversationPhase phase,
    required VoiceActivityPhase vasPhase,
    required bool ttsOrTxBlocking,
    required bool sttHoldingWhisper,
    bool deviceStandby = false,
    bool noteTakingActive = false,
  }) {
    return canRunHeavyVision(
      phase: phase,
      vasPhase: vasPhase,
      ttsOrTxBlocking: ttsOrTxBlocking,
      sttHoldingWhisper: sttHoldingWhisper,
      deviceStandby: deviceStandby,
      noteTakingActive: noteTakingActive,
    );
  }
}
