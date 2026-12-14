import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/utils/halo_session_ui_status.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/voice/voice_session_mode.dart';

void main() {
  group('HaloSessionUiStatus pause UX', () {
    test('userSpeaking + toolActivity stays listening not thinking', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.conversing,
        agentSpeaking: false,
        phase: ConversationPhase.userSpeaking,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        toolActivityActive: true,
      );
      expect(status, HaloSessionUiStatus.listening);
    });

    test('awaitingAgent is thinking', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.conversing,
        agentSpeaking: false,
        phase: ConversationPhase.awaitingAgent,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        toolActivityActive: false,
      );
      expect(status, HaloSessionUiStatus.thinking);
    });

    test('isCharging overrides all other states', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.conversing,
        agentSpeaking: true,
        phase: ConversationPhase.agentSpeaking,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        isCharging: true,
        isStandby: true,
        isNoteTakingActive: true,
      );
      expect(status, HaloSessionUiStatus.charging);
      expect(HaloSessionUiStatus.androidNotificationText(status), 'Charging');
    });

    test('isStandby overrides capturingMemory and speaking', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.conversing,
        agentSpeaking: true,
        phase: ConversationPhase.agentSpeaking,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        isStandby: true,
        isNoteTakingActive: true,
      );
      expect(status, HaloSessionUiStatus.standby);
      expect(HaloSessionUiStatus.androidNotificationText(status), 'Standby');
    });

    test('isNoteTakingActive returns capturingMemory', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.capturing,
        agentSpeaking: false,
        phase: ConversationPhase.idle,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        isNoteTakingActive: true,
      );
      expect(status, HaloSessionUiStatus.capturingMemory);
      expect(
        HaloSessionUiStatus.androidNotificationText(status),
        'Capturing for memory…',
      );
    });

    test('untriggered idle returns idle and Tap to open Noa', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.idle,
        agentSpeaking: false,
        phase: ConversationPhase.idle,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
      );
      expect(status, HaloSessionUiStatus.idle);
      expect(
        HaloSessionUiStatus.androidNotificationText(status),
        'Tap to open Noa',
      );
    });
    test('haloLinked false wins over charging and speaking', () {
      final status = HaloSessionUiStatus.resolve(
        sessionPhase: SessionPhase.conversing,
        agentSpeaking: true,
        phase: ConversationPhase.agentSpeaking,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
        isCharging: true,
        haloLinked: false,
      );
      expect(status, HaloSessionUiStatus.haloDisconnected);
      expect(
        HaloSessionUiStatus.androidNotificationText(status),
        'Halo disconnected',
      );
    });

    test('joining is connecting, LiveKit disconnected is reconnecting', () {
      String resolve(SessionPhase frame) => HaloSessionUiStatus.resolve(
        sessionPhase: frame,
        agentSpeaking: false,
        phase: ConversationPhase.idle,
        overlayTyping: false,
        voiceSessionMode: VoiceSessionMode.hybridListening,
      );
      expect(resolve(SessionPhase.joining), HaloSessionUiStatus.connecting);
      expect(
        resolve(SessionPhase.initializing),
        HaloSessionUiStatus.connecting,
      );
      expect(
        resolve(SessionPhase.disconnected),
        HaloSessionUiStatus.reconnecting,
      );
      expect(
        HaloSessionUiStatus.androidNotificationText(
          HaloSessionUiStatus.reconnecting,
        ),
        'Reconnecting…',
      );
    });
  });
}
