import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/features/chat/widgets/user_transcribing_hint.dart';

void main() {
  testWidgets('UserTranscribingHint shows listening label', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: UserTranscribingHint())),
    );

    expect(find.text(ChatConstants.userTranscribingHintLabel), findsOneWidget);
  });
}
