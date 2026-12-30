import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/stt_audio_service.dart';

void main() {
  bool discards(
    ConversationPhase phase, {
    bool goodbye = false,
    bool canRecover = false,
    bool roomComingBack = false,
  }) => SttAudioService.shouldDiscardLateText(
    phase: phase,
    endedByGoodbye: goodbye,
    canRecoverFromTimeout: canRecover,
    roomComingBack: roomComingBack,
  );

  group('text Whisper finishes after the conversation closed', () {
    test('never reopens a conversation the user said goodbye to', () {
      for (final phase in [
        ConversationPhase.idle,
        ConversationPhase.timedOut,
      ]) {
        expect(discards(phase, goodbye: true), isTrue);
        expect(discards(phase, goodbye: true, canRecover: true), isTrue);
        expect(discards(phase, goodbye: true, roomComingBack: true), isTrue);
      }
    });

    test('is still recovered after a silence timeout or a room drop', () {
      expect(discards(ConversationPhase.idle, canRecover: true), isFalse);
      expect(discards(ConversationPhase.idle, roomComingBack: true), isFalse);
      expect(discards(ConversationPhase.idle), isTrue);
    });

    test('is sent while the conversation is open', () {
      expect(discards(ConversationPhase.userSpeaking), isFalse);
      expect(discards(ConversationPhase.postResponse), isFalse);
    });
  });
}
