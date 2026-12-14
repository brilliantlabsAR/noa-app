import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/bluetooth/widgets/voice_session_status.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/conversation_coordinator.dart';

void main() {
  group('voiceSessionVisualFor pause UX', () {
    test('userSpeaking stays Listening even with leftover thinking label', () {
      final status = voiceSessionVisualFor(
        phase: ConversationPhase.userSpeaking,
        agentSpeaking: false,
        toolActivityLabel: AgentToolActivity.awaitingReplyLabel,
      );
      expect(status.label, 'Listening…');
    });

    test('awaitingAgent prefers tool label over phase', () {
      final tool = voiceSessionVisualFor(
        phase: ConversationPhase.awaitingAgent,
        agentSpeaking: false,
        toolActivityLabel: 'Checking memory…',
      );
      expect(tool.label, 'Checking memory…');
    });

    test('awaitingAgent without tool shows thinking', () {
      final thinking = voiceSessionVisualFor(
        phase: ConversationPhase.awaitingAgent,
        agentSpeaking: false,
        toolActivityLabel: null,
      );
      expect(thinking.label, 'Noa is thinking…');
    });

    test('awaitingUserSpeech ignores tool label', () {
      final status = voiceSessionVisualFor(
        phase: ConversationPhase.awaitingUserSpeech,
        agentSpeaking: false,
        toolActivityLabel: AgentToolActivity.awaitingReplyLabel,
      );
      expect(status.label, 'Listening…');
    });

    test('isSessionOffline returns Voice Inactive', () {
      final status = voiceSessionVisualFor(
        phase: ConversationPhase.idle,
        agentSpeaking: false,
        isSessionOffline: true,
      );
      expect(status.label, 'Voice Inactive');
    });

    test('isNoteTakingActive when idle returns Capturing for memory…', () {
      final status = voiceSessionVisualFor(
        phase: ConversationPhase.idle,
        agentSpeaking: false,
        isNoteTakingActive: true,
      );
      expect(status.label, 'Capturing for memory…');
    });

    test('isNoteTakingActive false when idle in VAS returns Say Hey Noa', () {
      final status = voiceSessionVisualFor(
        phase: ConversationPhase.idle,
        agentSpeaking: false,
        isNoteTakingActive: false,
        isVasOverride: true,
      );
      expect(status.label, "Say 'Hey Noa'");
    });

    test(
      'isNoteTakingActive false when idle in non-VAS returns Listening…',
      () {
        final status = voiceSessionVisualFor(
          phase: ConversationPhase.idle,
          agentSpeaking: false,
          isNoteTakingActive: false,
          isVasOverride: false,
        );
        expect(status.label, 'Listening…');
      },
    );
  });

  group('voiceSessionActionFor', () {
    VoiceSessionAction? action({
      required ConversationPhase phase,
      bool agentSpeaking = false,
      bool isNoteTakingActive = false,
      bool isSessionOffline = false,
      bool isVas = true,
    }) {
      return voiceSessionActionFor(
        phase: phase,
        agentSpeaking: agentSpeaking,
        isNoteTakingActive: isNoteTakingActive,
        isSessionOffline: isSessionOffline,
        isVasOverride: isVas,
        onStartCapture: () {},
        onStopCapture: () {},
        onEndConversation: () {},
      );
    }

    test('VAS idle shows play to start capturing for memory', () {
      final a = action(phase: ConversationPhase.idle);
      expect(a?.icon, Icons.play_arrow_rounded);
      expect(a?.tooltip, 'Start capturing for memory');
    });

    test('open note shows stop capturing', () {
      final a = action(phase: ConversationPhase.idle, isNoteTakingActive: true);
      expect(a?.icon, Icons.stop_rounded);
      expect(a?.tooltip, 'Stop capturing for memory');
    });

    test('conversing shows stop to end the conversation', () {
      for (final phase in [
        ConversationPhase.awaitingUserSpeech,
        ConversationPhase.userSpeaking,
        ConversationPhase.awaitingAgent,
        ConversationPhase.agentSpeaking,
        ConversationPhase.postResponse,
      ]) {
        final a = action(phase: phase);
        expect(a?.icon, Icons.stop_rounded, reason: phase.name);
        expect(a?.tooltip, 'End conversation', reason: phase.name);
      }
    });

    test('non-VAS idle and offline have no action', () {
      expect(action(phase: ConversationPhase.idle, isVas: false), isNull);
      expect(
        action(phase: ConversationPhase.idle, isSessionOffline: true),
        isNull,
      );
    });
  });
}
