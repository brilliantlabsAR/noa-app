import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/low_power_voice_dialog.dart';

void main() {
  Future<LowPowerVoiceChoice?> Function() open(WidgetTester tester) {
    LowPowerVoiceChoice? result;
    var done = false;
    return () async {
      final context = tester.element(find.byType(Scaffold));
      showLowPowerVoiceDialog(context).then((c) {
        result = c;
        done = true;
      });
      await tester.pumpAndSettle();
      return done ? result : null;
    };
  }

  Future<void> pumpHost(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: SizedBox.expand())),
  );

  testWidgets('says what is on and offers both choices', (tester) async {
    await pumpHost(tester);
    await open(tester)();
    // Tests run on the host, not iOS: the Android wording.
    expect(find.text('Battery Saver is on'), findsOneWidget);
    expect(find.text('Turn off'), findsOneWidget);
    expect(find.text('Keep going'), findsOneWidget);
  });

  testWidgets('Keep going closes it with that choice', (tester) async {
    await pumpHost(tester);
    LowPowerVoiceChoice? choice;
    showLowPowerVoiceDialog(tester.element(find.byType(Scaffold)))
        .then((c) => choice = c);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();
    expect(choice, LowPowerVoiceChoice.keepGoing);
    expect(find.text('Battery Saver is on'), findsNothing);
  });

  testWidgets('tapping outside counts as keep going', (tester) async {
    await pumpHost(tester);
    LowPowerVoiceChoice? choice;
    showLowPowerVoiceDialog(tester.element(find.byType(Scaffold)))
        .then((c) => choice = c);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(choice, LowPowerVoiceChoice.keepGoing);
  });

  testWidgets('a tap on the card itself does not close it', (tester) async {
    await pumpHost(tester);
    LowPowerVoiceChoice? choice;
    showLowPowerVoiceDialog(tester.element(find.byType(Scaffold)))
        .then((c) => choice = c);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Battery Saver is on'));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    expect(find.text('Battery Saver is on'), findsOneWidget);
  });

  testWidgets('closed by navigation is no choice, not keep going', (
    tester,
  ) async {
    await pumpHost(tester);
    LowPowerVoiceChoice? choice;
    final context = tester.element(find.byType(Scaffold));
    showLowPowerVoiceDialog(context).then((c) => choice = c);
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(choice, LowPowerVoiceChoice.dismissed);
  });

  testWidgets('Turn off closes it with that choice', (tester) async {
    await pumpHost(tester);
    LowPowerVoiceChoice? choice;
    showLowPowerVoiceDialog(tester.element(find.byType(Scaffold)))
        .then((c) => choice = c);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn off'));
    await tester.pumpAndSettle();
    expect(choice, LowPowerVoiceChoice.turnOff);
  });

  testWidgets('buttons are big enough to tap', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHost(tester);
    showLowPowerVoiceDialog(tester.element(find.byType(Scaffold)));
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
