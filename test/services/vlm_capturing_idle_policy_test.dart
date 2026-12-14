import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/vlm_capturing_idle_policy.dart';
import 'package:noa/services/voice/vas/vas_public_state.dart';

void main() {
  test('postResponse stays conversation-open (no mid-turn VLM)', () {
    expect(
      VlmCapturingIdlePolicy.isConversationOpen(
        phase: ConversationPhase.postResponse,
        vasPhase: VoiceActivityPhase.conversing,
      ),
      isTrue,
    );
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.postResponse,
        vasPhase: VoiceActivityPhase.conversing,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
      ),
      isFalse,
    );
  });

  test('capturing idle allows VLM and Gemma', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
      ),
      isTrue,
    );
  });

  test('idle conversation still blocks while VAS is conversing', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.conversing,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
      ),
      isFalse,
    );
  });

  test('TTS blocks even in listening idle', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: true,
        sttHoldingWhisper: false,
      ),
      isFalse,
    );
  });

  test('follow-up phases stay blocked until capturing idle', () {
    const blocked = [
      ConversationPhase.awaitingAgent,
      ConversationPhase.awaitingUserSpeech,
      ConversationPhase.agentSpeaking,
      ConversationPhase.userSpeaking,
    ];
    for (final phase in blocked) {
      expect(
        VlmCapturingIdlePolicy.canRunHeavyVision(
          phase: phase,
          vasPhase: VoiceActivityPhase.conversing,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: false,
        ),
        isFalse,
        reason: '$phase must not run VLM/Gemma',
      );
    }
  });

  test('capturing idle runs VLM captions (speech onset is not an input)', () {
    // Room talk used to cancel captions 5–7× per frame (Whisper/VLM thrash);
    // wake word / button / standby wake preempt explicitly instead.
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
      ),
      isTrue,
    );
  });

  group('canRunGemmaEmbed', () {
    test('capturing idle allows Gemma (speech onset is not an input)', () {
      // Plain speech onset (talking to someone else) no longer pauses Gemma;
      // the wake word preempts it explicitly.
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: false,
        ),
        isTrue,
      );
    });

    test('STT holding Whisper still blocks Gemma', () {
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: true,
        ),
        isFalse,
      );
    });

    test('TTS still blocks Gemma', () {
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: true,
          sttHoldingWhisper: false,
        ),
        isFalse,
      );
    });

    test('note-taking still blocks Gemma', () {
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: false,
          noteTakingActive: true,
        ),
        isFalse,
      );
    });

    test('open conversation still blocks Gemma', () {
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.awaitingUserSpeech,
          vasPhase: VoiceActivityPhase.conversing,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: false,
        ),
        isFalse,
      );
    });

    test('device standby still allows Gemma drain', () {
      expect(
        VlmCapturingIdlePolicy.canRunGemmaEmbed(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: true,
          deviceStandby: true,
          noteTakingActive: true,
        ),
        isTrue,
      );
    });
  });

  test(
    'capturing standby drains queued captions even with leftover STT hold',
    () {
      expect(
        VlmCapturingIdlePolicy.canRunHeavyVision(
          phase: ConversationPhase.idle,
          vasPhase: VoiceActivityPhase.listening,
          ttsOrTxBlocking: false,
          sttHoldingWhisper: true,
          deviceStandby: true,
        ),
        isTrue,
      );
    },
  );

  test('capturing standby still blocks while a conversation is open', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.agentSpeaking,
        vasPhase: VoiceActivityPhase.conversing,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
        deviceStandby: true,
      ),
      isFalse,
    );
  });

  test('capturing standby still blocks while TTS is playing', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: true,
        sttHoldingWhisper: false,
        deviceStandby: true,
      ),
      isFalse,
    );
  });

  test('note-taking blocks in the STT rotation gap', () {
    // Mid-session rotation: the clip just finished, so nothing is holding
    // Whisper and no speech onset is confirmed — the pre-fix gate read this
    // as capturing idle and unloaded Whisper under a live capture.
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
        noteTakingActive: true,
      ),
      isFalse,
    );
  });

  test('device standby drains even with a note-taking hold left over', () {
    // The hangover is counted off mic frames, so a hold that is still set when
    // the glasses sleep never clears. Honouring it here would block the drain
    // window permanently.
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
        deviceStandby: true,
        noteTakingActive: true,
      ),
      isTrue,
    );
  });

  test('note-taking still blocks a standby drain while TTS is playing', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: true,
        sttHoldingWhisper: false,
        deviceStandby: true,
        noteTakingActive: true,
      ),
      isFalse,
    );
  });

  test('backlog drains once the note-taking session ends', () {
    expect(
      VlmCapturingIdlePolicy.canRunHeavyVision(
        phase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        ttsOrTxBlocking: false,
        sttHoldingWhisper: false,
        noteTakingActive: false,
      ),
      isTrue,
    );
  });
}
