import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/widgets/user_listening_bubble.dart';
import 'package:noa/widgets/thinking_dots.dart';

void main() {
  testWidgets('UserListeningBubble shows thinking dots and Listening label', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UserListeningBubble())),
    );

    expect(find.byType(ThinkingDots), findsOneWidget);
    expect(find.text(ChatConstants.userTranscribingHintLabel), findsOneWidget);
  });
}
