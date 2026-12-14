import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/widgets/low_storage_voice_dialog.dart';

void main() {
  const gb = 1000 * 1000 * 1000;

  Future<void> pumpHost(WidgetTester tester) => tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: SizedBox.expand())),
  );

  testWidgets('says how much is needed and offers cloud voice', (tester) async {
    await pumpHost(tester);
    LowStorageVoiceChoice? choice;
    showLowStorageVoiceDialog(
      tester.element(find.byType(Scaffold)),
      neededBytes: 2 * gb,
    ).then((c) => choice = c);
    await tester.pumpAndSettle();
    expect(find.text('Not enough space for on-device voice'), findsOneWidget);
    expect(find.textContaining('2.0 GB'), findsOneWidget);
    await tester.tap(find.text('Use cloud voice'));
    await tester.pumpAndSettle();
    expect(choice, LowStorageVoiceChoice.cloud);
  });

  testWidgets('a tap outside does not choose for the user', (tester) async {
    await pumpHost(tester);
    LowStorageVoiceChoice? choice;
    showLowStorageVoiceDialog(
      tester.element(find.byType(Scaffold)),
      neededBytes: 2 * gb,
    ).then((c) => choice = c);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    expect(find.text('Not enough space for on-device voice'), findsOneWidget);
  });

  testWidgets('buttons are big enough to tap', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHost(tester);
    showLowStorageVoiceDialog(
      tester.element(find.byType(Scaffold)),
      neededBytes: 2 * gb,
    );
    await tester.pumpAndSettle();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
