import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/tap_outside_unfocus.dart';
import 'package:noa/features/chat/widgets/noa_chat_input_bar.dart';

void main() {
  Future<(FocusNode, TextEditingController)> pumpBar(
    WidgetTester tester,
  ) async {
    final focusNode = FocusNode();
    final controller = TextEditingController();
    addTearDown(focusNode.dispose);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        actions: tapOutsideUnfocusActions,
        home: Scaffold(
          body: Column(
            children: [
              const SizedBox(key: Key('outside'), height: 200, width: 300),
              Padding(
                padding: const EdgeInsets.all(16),
                child: NoaChatInputBar(
                  controller: controller,
                  focusNode: focusNode,
                  isSending: false,
                  hintText: 'Talk',
                  onSend: (_) {},
                  onVoiceTap: () {},
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return (focusNode, controller);
  }

  testWidgets('touch outside the field drops focus (keyboard hides)', (
    tester,
  ) async {
    final (focusNode, _) = await pumpBar(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);

    await tester.tap(find.byKey(const Key('outside')));
    await tester.pump();
    expect(focusNode.hasFocus, isFalse);
  });

  testWidgets('tapping the send/mic disc keeps focus', (tester) async {
    final (focusNode, controller) = await pumpBar(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    controller.text = 'hi';
    await tester.pump();

    final bar = tester.getRect(find.byType(NoaChatInputBar));
    await tester.tapAt(Offset(bar.right - 10, bar.center.dy));
    await tester.pump();
    expect(focusNode.hasFocus, isTrue);
  });
}
