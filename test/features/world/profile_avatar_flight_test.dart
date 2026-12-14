import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/world/widgets/profile_avatar_flight.dart';

void main() {
  const from = Rect.fromLTWH(40, 500, 48, 48);
  const to = Rect.fromLTWH(60, 100, 280, 280);
  const face = Key('face');

  Future<AnimationController> pump(WidgetTester tester) async {
    final ctrl = AnimationController(
      vsync: tester,
      duration: const Duration(milliseconds: 400),
    );
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Stack(
          children: [
            ProfileAvatarFlight(
              animation: ctrl,
              from: from,
              to: to,
              child: const SizedBox(key: face, width: 280, height: 280),
            ),
          ],
        ),
      ),
    );
    return ctrl;
  }

  testWidgets('takes off from the map face box', (tester) async {
    await pump(tester);
    expect(tester.getRect(find.byType(FittedBox)), from);
  });

  testWidgets('is gone once the card is open, so only one avatar shows', (
    tester,
  ) async {
    final ctrl = await pump(tester);
    ctrl.forward();
    await tester.pumpAndSettle();
    expect(find.byKey(face), findsNothing);
  });

  testWidgets('closing lands back on the map face box', (tester) async {
    final ctrl = await pump(tester);
    ctrl.value = 1;
    await tester.pump();
    ctrl.reverse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final mid = tester.getRect(find.byType(FittedBox));
    expect(mid.width, greaterThan(from.width));
    expect(mid.width, lessThan(to.width));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(FittedBox)), from);
  });
}
