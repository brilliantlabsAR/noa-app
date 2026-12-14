import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/voice_policy.dart';
import 'package:noa/services/voice/voice_session_owner.dart';
import 'package:noa/services/voice_activity_service.dart';

/// Regression checklist (run manually on device before release):
/// - Connect → Hey Noa → speak → interrupt.
/// - Genesis questionnaire typed answers (no overlay voice).
/// - Story readout + open-ended reply; owner switch mid-flight.
/// - Mini-app speak when encounter idle.
/// - Disconnect mid-TTS; overlay + mic gate recovery.
/// - On-device voice language: switch in Settings (e.g. Japanese, Korean,
///   Chinese) without app restart; no spurious LiveKit re-init from
///   local-only voice changes; verify Whisper + TTS reload.
/// - Local interrupt during agent TTS: coordinator/VAS teardown and mic recovery.
void main() {
  test('VoicePolicy value equality is stable for memoization', () {
    const a = VoicePolicy(
      overlaySessionOwner: VoiceSessionOwner.encounter,
      coordinatorOwner: VoiceSessionOwner.encounter,
      coordinatorEpoch: 3,
      conversationPhase: ConversationPhase.idle,
      vasPhase: VoiceActivityPhase.listening,
      roomStatus: RoomConnectionStatus.connected,
    );
    const b = VoicePolicy(
      overlaySessionOwner: VoiceSessionOwner.encounter,
      coordinatorOwner: VoiceSessionOwner.encounter,
      coordinatorEpoch: 3,
      conversationPhase: ConversationPhase.idle,
      vasPhase: VoiceActivityPhase.listening,
      roomStatus: RoomConnectionStatus.connected,
    );
    const c = VoicePolicy(
      overlaySessionOwner: VoiceSessionOwner.genesis,
      coordinatorOwner: VoiceSessionOwner.encounter,
      coordinatorEpoch: 3,
      conversationPhase: ConversationPhase.idle,
      vasPhase: VoiceActivityPhase.listening,
      roomStatus: RoomConnectionStatus.connected,
    );

    expect(a, equals(b));
    expect(a, isNot(equals(c)));
    expect(a.encounterOrGenesisOwnsOverlay, isTrue);
    expect(
      const VoicePolicy(
        overlaySessionOwner: VoiceSessionOwner.miniApp,
        coordinatorOwner: VoiceSessionOwner.miniApp,
        coordinatorEpoch: 1,
        conversationPhase: ConversationPhase.idle,
        vasPhase: VoiceActivityPhase.listening,
        roomStatus: RoomConnectionStatus.disconnected,
      ).encounterOrGenesisOwnsOverlay,
      isFalse,
    );
  });
}
