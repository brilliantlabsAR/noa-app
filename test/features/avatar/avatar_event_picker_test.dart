import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/widgets/avatar_event_picker.dart';

const _evolution = AvatarEvent(
  kind: AvatarEventKind.evolution,
  calloutLabel: 'Hey, lets \ntalk',
  title: 'EVOLUTION',
  subtitle: 'Your avatar wants to talk.',
  needsPlayer: true,
);

const _pvpTurn = AvatarEvent(
  kind: AvatarEventKind.pvp,
  calloutLabel: 'Your turn',
  title: 'SARA',
  subtitle: 'Your turn against @sara.',
  needsPlayer: true,
);

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required ValueChanged<AvatarEvent> onPick,
    required VoidCallback onDismiss,
    Size size = const Size(400, 800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AvatarEventPicker(
            events: const [_evolution, _pvpTurn],
            onPick: onPick,
            onDismiss: onDismiss,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('one row per event; a row tap picks that event', (tester) async {
    AvatarEvent? picked;
    var dismissed = 0;
    await pump(tester, onPick: (e) => picked = e, onDismiss: () => dismissed++);

    expect(find.text('EVOLUTION'), findsOneWidget);
    expect(find.text('SARA'), findsOneWidget);

    await tester.tap(find.text('Your turn against @sara.'));
    expect(picked, _pvpTurn);
    expect(dismissed, 0);
  });

  testWidgets('tap outside the rows closes the list', (tester) async {
    AvatarEvent? picked;
    var dismissed = 0;
    await pump(tester, onPick: (e) => picked = e, onDismiss: () => dismissed++);

    await tester.tapAt(const Offset(200, 20));
    expect(dismissed, 1);
    expect(picked, isNull);
  });

  testWidgets('fits a small phone without overflow', (tester) async {
    await pump(
      tester,
      onPick: (_) {},
      onDismiss: () {},
      size: const Size(320, 480),
    );
    expect(tester.takeException(), isNull);
  });
}
