import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/toast/noa_toast.dart';
import 'package:overlay_support/overlay_support.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      const OverlaySupport.global(
        child: MaterialApp(home: Scaffold(body: SizedBox.expand())),
      ),
    );
  }

  /// Ends every toast so no timer outlives the test.
  Future<void> clear(WidgetTester tester) async {
    for (final item in [...NoaToasts.items.value]) {
      NoaToasts.dismiss(item.id);
    }
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final (label, platform, inset) in [
    ('iPhone with a Dynamic Island', TargetPlatform.iOS, 59.0),
    ('iPhone with a notch', TargetPlatform.iOS, 47.0),
    ('Android', TargetPlatform.android, 24.0),
  ]) {
    testWidgets('$label: a toast is never drawn over the status bar', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 844),
            padding: EdgeInsets.only(top: inset),
            viewPadding: EdgeInsets.only(top: inset),
          ),
          child: OverlaySupport.global(
            child: MaterialApp(
              theme: ThemeData(platform: platform),
              home: const Scaffold(body: SizedBox.expand()),
            ),
          ),
        ),
      );
      LocalNotification.showInfo('Start Noa first');
      // Every frame of the grow, then at rest.
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 40));
        final text = find.text('Start Noa first');
        if (text.evaluate().isNotEmpty) {
          expect(tester.getTopLeft(text).dy, greaterThanOrEqualTo(inset));
        }
      }
      expect(find.text('Start Noa first'), findsOneWidget);
      await clear(tester);
    });
  }

  testWidgets('progress: spinner stays, then turns into the result', (
    tester,
  ) async {
    await pumpApp(tester);
    final loading = LocalNotification.showProgress('Loading voice models…');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Loading voice models…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Far longer than a normal toast lives: still there.
    await tester.pump(const Duration(seconds: 20));
    expect(find.text('Loading voice models…'), findsOneWidget);

    loading.done('Voice is ready');
    // One frame starts the crossfade, then let it finish.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Voice is ready'), findsOneWidget);
    expect(find.text('Loading voice models…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(NoaToasts.items.value, hasLength(1));

    // Ending twice does nothing more.
    loading.dismiss();
    loading.fail('nope');
    await tester.pump();
    expect(find.text('Voice is ready'), findsOneWidget);
    await clear(tester);
  });

  testWidgets('progress swiped away: the result still shows', (tester) async {
    await pumpApp(tester);
    final loading = LocalNotification.showProgress('Loading…');
    await tester.pump(const Duration(milliseconds: 500));
    NoaToasts.dismiss(NoaToasts.items.value.single.id);
    await tester.pump();
    loading.fail("Couldn't load");
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text("Couldn't load"), findsOneWidget);
    await clear(tester);
  });

  testWidgets('dismissed progress leaves nothing behind', (tester) async {
    await pumpApp(tester);
    final loading = LocalNotification.showProgress('Loading…');
    await tester.pump(const Duration(milliseconds: 500));
    loading.dismiss();
    await tester.pump();
    expect(NoaToasts.items.value, isEmpty);
    loading.done('late');
    await tester.pump();
    expect(NoaToasts.items.value, isEmpty);
  });

  testWidgets('"Open" shows only when the toast can be opened', (tester) async {
    await pumpApp(tester);
    var opened = 0;
    LocalNotification.showInfo(
      'Mia sent you a friend request',
      onTap: () => opened++,
      actionLabel: 'Open',
    );
    // One frame to mount the pill, then let it grow to full width.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Open'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(opened, 1);
    expect(NoaToasts.items.value, isEmpty);

    LocalNotification.showInfo('No tap here', actionLabel: 'Open');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Open'), findsNothing);
    await clear(tester);
  });

  testWidgets('an empty message shows nothing', (tester) async {
    await pumpApp(tester);
    LocalNotification.showInfo('   ');
    await tester.pump(const Duration(milliseconds: 500));
    expect(NoaToasts.items.value, isEmpty);
  });

  testWidgets('the face slides in from the left edge', (tester) async {
    await pumpApp(tester);
    LocalNotification.showInfo('Hello');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final early = tester.getTopLeft(find.text('💬')).dx;
    await tester.pump(const Duration(milliseconds: 600));
    final rest = tester.getTopLeft(find.text('💬')).dx;
    expect(early, lessThan(rest));
    await clear(tester);
  });

  testWidgets('time up: the toast animates out, then is gone', (tester) async {
    await pumpApp(tester);
    LocalNotification.showInfo(
      'Bye soon',
      duration: const Duration(seconds: 1),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final rest = tester.getTopLeft(find.text('💬')).dx;
    // Past the 1 s timer: the bubble folds first, then the face slides
    // out; part way through it is still on screen.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 200));
    expect(NoaToasts.items.value, hasLength(1));
    expect(tester.getTopLeft(find.text('💬')).dx, lessThan(rest));
    // Out, then the host's fade.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(NoaToasts.items.value, isEmpty);
    expect(find.text('Bye soon'), findsNothing);
  });

  testWidgets('a result in place of the spinner does not slide in again', (
    tester,
  ) async {
    await pumpApp(tester);
    final loading = LocalNotification.showProgress('Loading…');
    await tester.pump(const Duration(milliseconds: 600));
    loading.done('Ready');
    await tester.pump();
    final first = tester.getTopLeft(find.text('✅')).dx;
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getTopLeft(find.text('✅')).dx, first);
    await clear(tester);
  });

  testWidgets('a new toast while one slides out replaces it, slides in', (
    tester,
  ) async {
    await pumpApp(tester);
    LocalNotification.showInfo('Old', duration: const Duration(seconds: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    // Past its time: sliding out.
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 50));
    LocalNotification.showInfo('New');
    await tester.pump();
    expect(NoaToasts.items.value.map((i) => i.message), ['New']);
    await tester.pump(const Duration(milliseconds: 40));
    final early = tester.getTopLeft(find.text('💬').last).dx;
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Old'), findsNothing);
    expect(tester.getTopLeft(find.text('💬')).dx, greaterThan(early));
    await clear(tester);
  });

  testWidgets('the stack back to one: that toast does not slide in again', (
    tester,
  ) async {
    await pumpApp(tester);
    LocalNotification.showInfo('First');
    await tester.pump(const Duration(milliseconds: 600));
    LocalNotification.showInfo('Second');
    await tester.pump(const Duration(milliseconds: 400));
    NoaToasts.dismiss(NoaToasts.items.value.last.id);
    await tester.pump();
    final first = tester.getTopLeft(find.text('💬').last).dx;
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.getTopLeft(find.text('💬')).dx, first);
    await clear(tester);
  });
}
