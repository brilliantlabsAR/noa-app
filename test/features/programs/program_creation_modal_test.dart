import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/models/program_models.dart';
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

void main() {
  testWidgets('Create without a description shows an error; typing one '
      'clears it and creates the app with that text', (tester) async {
    Program? created;
    var closed = false;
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
                  created = await ProgramCreationModal.show(context);
                  closed = true;
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(seconds: 1));

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'Weather');
    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Add a short description of what your app does.'),
      findsOneWidget,
    );
    expect(closed, isFalse);

    await tester.enterText(fields.at(1), 'Reads the forecast');
    await tester.pump(const Duration(seconds: 1));
    expect(
      find.text('Add a short description of what your app does.'),
      findsNothing,
    );

    await tester.tap(find.text('Create'));
    await tester.pump(const Duration(seconds: 1));
    expect(closed, isTrue);
    expect(created?.name, 'Weather');
    expect(created?.description, 'Reads the forecast');
  });
}
