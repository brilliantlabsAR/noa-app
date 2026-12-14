import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/world/providers/map_location_off_tap_provider.dart';
import 'package:noa/features/world/widgets/map_location_off_prompt.dart';

class _FakeGate extends LocationGateNotifier {
  _FakeGate(this.initial);

  final LocationGateState initial;

  @override
  LocationGateState build() => initial;
}

/// The note over a full-screen tap counter standing in for everything under
/// it (the avatar, the Noa button and the dock sit above it in the shell).
Future<(ProviderContainer, List<Offset>)> _pump(
  WidgetTester tester,
  LocationGateState gate, {
  double textScale = 0.7,
}) async {
  final taps = <Offset>[];
  final container = ProviderContainer(
    overrides: [locationGateProvider.overrideWith(() => _FakeGate(gate))],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        // The test font draws every glyph as a full square, far wider than
        // the app font; scale it down so the one-line note fits as on device.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => taps.add(d.localPosition),
              ),
              const MapLocationOffPrompt(),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return (container, taps);
}

const _offJustDenied = LocationGateState(
  status: LocationGateStatus.hardBlocked,
  osPromptAttempted: true,
  dismissed: true,
);

const _offOnLaunch = LocationGateState(
  status: LocationGateStatus.hardBlocked,
  dismissed: true,
);

double _noteOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(
      find.ancestor(
        of: find.text('Location is off'),
        matching: find.byType(AnimatedOpacity),
      ),
    )
    .opacity;

Future<void> _tapMap(WidgetTester tester, ProviderContainer container) async {
  container.read(mapLocationOffTapProvider.notifier).tapped();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  for (final (name, gate) in [
    ('right after a denial', _offJustDenied),
    ('on a later launch', _offOnLaunch),
  ]) {
    testWidgets('$name the note never shows on its own and takes no taps', (
      tester,
    ) async {
      final (_, taps) = await _pump(tester, gate);
      final screen = tester.getSize(find.byType(Scaffold));

      expect(_noteOpacity(tester), 0);
      await tester.pump(const Duration(seconds: 5));
      expect(_noteOpacity(tester), 0);

      // Centre (avatar) and the strip where the note would sit pass through.
      await tester.tapAt(screen.center(Offset.zero));
      await tester.tapAt(tester.getCenter(find.text('Location is off')));
      expect(taps, hasLength(2));
    });
  }

  testWidgets('a tap on the empty map shows it, then everything is free', (
    tester,
  ) async {
    final (container, taps) = await _pump(tester, _offJustDenied);
    final screen = tester.getSize(find.byType(Scaffold));

    await _tapMap(tester, container);
    expect(_noteOpacity(tester), 1);

    // Avatar spot (centre), top and bottom corners: not covered by the note.
    await tester.tapAt(screen.center(Offset.zero));
    await tester.tapAt(const Offset(10, 10));
    await tester.tapAt(Offset(10, screen.height - 10));
    expect(taps, hasLength(3));

    // After 3 s it fades and its own strip passes taps through too.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(_noteOpacity(tester), 0);
    await tester.tapAt(tester.getCenter(find.text('Location is off')));
    expect(taps, hasLength(4));

    // Another tap shows it again.
    await _tapMap(tester, container);
    expect(_noteOpacity(tester), 1);
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  for (final width in [320.0, 375.0, 430.0]) {
    testWidgets('the note fits without overflow at ${width.toInt()} wide', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width * 3, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final (container, _) = await _pump(tester, _offOnLaunch, textScale: 1);
      await _tapMap(tester, container);
      expect(_noteOpacity(tester), 1);
      expect(tester.takeException(), isNull);
      expect(find.text('Turn on'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('nothing at all while location is on', (tester) async {
    final (_, taps) = await _pump(
      tester,
      const LocationGateState(status: LocationGateStatus.granted),
    );
    expect(find.text('Location is off'), findsNothing);
    await tester.tapAt(const Offset(200, 400));
    expect(taps, hasLength(1));
  });
}
