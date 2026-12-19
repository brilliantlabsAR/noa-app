import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/models/quick_build_plan.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/ui/widgets/program_creation_modal.dart';

/// No disk or API: an empty catalog, so no name is a duplicate.
class _EmptyProgramsNotifier extends ProgramsNotifier {
  @override
  ProgramsState build() {
    return const ProgramsState(
      programsById: {},
      mapping: TriggerMapping(
        doubleTapProgramId: null,
        longPressProgramId: null,
        holdProgramId: null,
        patternMaxIntervalMs: 400,
        patterns: <PatternBinding>[],
      ),
    );
  }
}

/// Opens the create sheet from a button and records what it returns.
class _Opened {
  ProgramCreationResult? result;
  var closed = false;
}

Future<_Opened> _openSheet(WidgetTester tester) async {
  final opened = _Opened();
  // A phone-sized screen, so the whole sheet is on screen and tappable.
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        programsNotifierProvider.overrideWith(_EmptyProgramsNotifier.new),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                opened.result = await ProgramCreationModal.show(context);
                opened.closed = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // First frame starts the sheet's slide-in; the second ends it.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return opened;
}

Future<void> _tapAndSettle(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('Quick: three answers and a name make the app and its plan', (
    tester,
  ) async {
    final opened = await _openSheet(tester);

    await _tapAndSettle(tester, 'Take a photo');
    await _tapAndSettle(tester, 'Next');
    await _tapAndSettle(tester, 'Read out any text you see');
    await _tapAndSettle(tester, 'Next');
    // Show on Halo starts picked; add speech.
    await _tapAndSettle(tester, 'Say it out loud');
    await _tapAndSettle(tester, 'Next');
    expect(find.text('Read out any text you see'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Sign Reader');
    await tester.pump(const Duration(seconds: 1));
    await _tapAndSettle(tester, 'Make it');

    expect(opened.closed, isTrue);
    final result = opened.result!;
    expect(result.program.name, 'Sign Reader');
    expect(result.program.description, 'Read out any text you see');
    expect(result.quickPlan?.input, QuickBuildInput.haloPhoto);
    expect(result.quickPlan?.outputs, {
      QuickBuildOutput.halo,
      QuickBuildOutput.speak,
    });
  });

  testWidgets('Create without a description shows an error; typing one '
      'clears it and creates the app with that text', (tester) async {
    final opened = await _openSheet(tester);
    await _tapAndSettle(tester, 'Studio');

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Weather');
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Add a short description of what your app does.'),
      findsOneWidget,
    );
    expect(opened.closed, isFalse);

    await tester.enterText(fields.at(1), 'Reads the forecast');
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Add a short description of what your app does.'),
      findsNothing,
    );

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(seconds: 1));
    expect(opened.closed, isTrue);
    expect(opened.result?.program.name, 'Weather');
    expect(opened.result?.program.description, 'Reads the forecast');
    expect(opened.result?.quickPlan, isNull);
  });
}
