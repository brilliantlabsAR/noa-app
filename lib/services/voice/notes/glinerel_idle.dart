import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/halo_audio_tx_bridge.dart';
import 'package:noa/services/stt_audio_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:noa/services/vlm_capturing_idle_policy.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/services/voice_activity_service.dart';

/// When background GLiNEREL work (Later mode, conversing measurements) may
/// use the NPU: the same capturing-idle rule as the vision models — no note,
/// conversation, speech, Noa voice or Halo audio — read straight from the
/// voice providers.
abstract final class GlinerelIdle {
  GlinerelIdle._();

  static bool check(Ref ref) {
    if (HaloAudioTxBridge.playbackOwnsGatt) {
      return false;
    }
    final phase = ref.read(conversationCoordinatorProvider);
    final vas = ref.read(voiceActivityServiceProvider);
    final ttsOrTxBlocking =
        ref.read(ttsAudioServiceProvider) ||
        ref.read(agentSpeakingProvider) ||
        phase == ConversationPhase.agentSpeaking ||
        HaloAudioTxBridge.isSpeechTransmitting;
    final sttHoldingWhisper =
        ref.read(sttAudioServiceProvider) ||
        phase == ConversationPhase.userSpeaking;
    return VlmCapturingIdlePolicy.canRunHeavyVision(
      phase: phase,
      vasPhase: vas.phase,
      ttsOrTxBlocking: ttsOrTxBlocking,
      sttHoldingWhisper: sttHoldingWhisper,
      deviceStandby: vas.deviceStandbyPaused,
      noteTakingActive: ref.read(isNoteTakingActiveProvider),
    );
  }

  /// Halo audio (Noa's voice or a cue) is on the air.
  static bool haloAudioOn() =>
      HaloAudioTxBridge.playbackOwnsGatt ||
      HaloAudioTxBridge.isSpeechTransmitting;

  /// Noa's voice is playing (phone or Halo) or being transmitted.
  static bool noaSpeaking(Ref ref) =>
      ref.read(ttsAudioServiceProvider) ||
      ref.read(agentSpeakingProvider) ||
      ref.read(conversationCoordinatorProvider) ==
          ConversationPhase.agentSpeaking;

  /// Later mode inside an open conversation: a quiet gap. Noa has finished
  /// and waits for the user, nobody speaks, no Halo audio, no note. A tag
  /// takes ~100 ms, so a long conversation is tagged as it goes instead of
  /// all at its end.
  static bool conversationGap(Ref ref) {
    if (haloAudioOn() || noaSpeaking(ref)) {
      return false;
    }
    if (ref.read(sttAudioServiceProvider) ||
        ref.read(isNoteTakingActiveProvider)) {
      return false;
    }
    final phase = ref.read(conversationCoordinatorProvider);
    return phase == ConversationPhase.awaitingUserSpeech ||
        phase == ConversationPhase.postResponse;
  }

  /// A conversation or Halo audio is on: Immediate note lines skip the model.
  static bool voiceBusy(Ref ref) {
    if (HaloAudioTxBridge.playbackOwnsGatt) {
      return true;
    }
    return VlmCapturingIdlePolicy.isConversationOpen(
      phase: ref.read(conversationCoordinatorProvider),
      vasPhase: ref.read(voiceActivityServiceProvider).phase,
    );
  }
}
