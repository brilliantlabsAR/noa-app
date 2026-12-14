import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/widgets/agent_voice_unavailable_hint.dart';

void main() {
  testWidgets('AgentVoiceUnavailableHint shows voice unavailable label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: AgentVoiceUnavailableHint())),
    );

    expect(
      find.text(ChatConstants.agentVoiceUnavailableHintLabel),
      findsOneWidget,
    );
  });
}
