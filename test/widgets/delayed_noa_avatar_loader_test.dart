import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';

void main() {
  testWidgets('stays empty for the delay, then shows the loader', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: DelayedNoaAvatarLoader(
            width: 80,
            height: 80,
            delay: Duration(milliseconds: 500),
          ),
        ),
      ),
    );
    expect(find.byType(NoaAvatarLoader), findsNothing);
    // Same footprint either way, so nothing around it moves.
    expect(
      tester.getSize(find.byType(DelayedNoaAvatarLoader)),
      const Size(80, 80),
    );

    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(NoaAvatarLoader), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 250));
    expect(find.byType(NoaAvatarLoader), findsOneWidget);
  });

  testWidgets('removed before the delay: no loader, no pending timer', (
    tester,
  ) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: DelayedNoaAvatarLoader(width: 80, height: 80),
      ),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(NoaAvatarLoader), findsNothing);
  });
}
