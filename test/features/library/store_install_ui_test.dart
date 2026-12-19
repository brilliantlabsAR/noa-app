import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/features/library/widgets/store_install_flight.dart';
import 'package:noa/features/library/widgets/store_install_progress.dart';
import 'package:noa/features/programs/providers/store_install_provider.dart';

Future<ProviderContainer> _pumpProgress(WidgetTester tester) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            height: 55,
            child: StoreInstallProgress(
              storeProgramId: 'app',
              child: SizedBox.expand(child: Text('card')),
            ),
          ),
        ),
      ),
    ),
  );
  return container;
}

void main() {
  testWidgets('shows nothing extra until an install starts', (tester) async {
    await _pumpProgress(tester);
    expect(find.text('card'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('follows the stages and ends on a check', (tester) async {
    final container = await _pumpProgress(tester);
    final installs = container.read(storeInstallProvider.notifier);

    installs.set('app', StoreInstallStage.adding);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Adding…'), findsOneWidget);
    final early = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;
    expect(early, greaterThan(0));
    expect(early, lessThan(StoreInstallStage.adding.progress));

    installs.set('app', StoreInstallStage.fetchingSteps);
    await tester.pumpAndSettle();
    expect(find.text('Getting steps…'), findsOneWidget);

    installs.set('app', StoreInstallStage.done);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
      tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      1.0,
    );

    installs.clear('app');
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('the flight lands and leaves nothing behind', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            ctx = context;
            return const SizedBox.expand();
          },
        ),
      ),
    );
    var landed = false;
    StoreInstallFlight.fly(
      context: ctx,
      from: const Rect.fromLTWH(20, 500, 300, 55),
      to: const Rect.fromLTWH(24, 100, 150, 44),
      card: const Text('flying'),
    ).then((_) => landed = true);
    await tester.pump();
    expect(find.text('flying'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(landed, isTrue);
    expect(find.text('flying'), findsNothing);
  });

  testWidgets('no flight when the system asks for less motion', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    var landed = false;
    StoreInstallFlight.fly(
      context: ctx,
      from: const Rect.fromLTWH(20, 500, 300, 55),
      to: const Rect.fromLTWH(24, 100, 150, 44),
      card: const Text('flying'),
    ).then((_) => landed = true);
    await tester.pump();
    expect(landed, isTrue);
    expect(find.text('flying'), findsNothing);
  });
}
