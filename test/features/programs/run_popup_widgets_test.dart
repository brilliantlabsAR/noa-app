import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_chrome.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_output.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_step_result.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_steps.dart';
import 'package:noa/features/programs/ui/widgets/run_popup/run_popup_view.dart';
import 'package:noa/widgets/components/base_button.dart';

List<RunStepView> _steps(int count, {int runningIndex = 1}) => [
  for (var i = 0; i < count; i++)
    RunStepView(
      nodeId: 'n$i',
      label: 'Step number $i with a fairly long descriptive label',
      icon: Icons.bolt_rounded,
      state: i < runningIndex
          ? RunStepState.done
          : (i == runningIndex ? RunStepState.running : RunStepState.waiting),
      activity: i == runningIndex ? 'Listening…' : null,
    ),
];

/// Small phone: the popup body must fit and scroll, never overflow.
Future<void> _pumpSmall(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(320, 568);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 288,
            height: 454,
            child: Column(
              children: [
                const RunPopupStatusLine(
                  phase: RunPopupPhase.running,
                  startedAt: null,
                ),
                Flexible(child: SingleChildScrollView(child: child)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  // Repeating shimmer / dots never settle — pump a fixed time instead.
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  group('step result box', () {
    final longText = List.filled(80, 'OCR line of text').join(' ');
    final results = <String, dynamic>{
      'n0': {'text': longText},
      'n1': {'statusCode': 200, 'body': '{"ok":true}'},
    };

    testWidgets('a done step opens its box, tap again closes it', (
      tester,
    ) async {
      await _pumpSmall(
        tester,
        RunPopupSteps(steps: _steps(3, runningIndex: 2), results: results),
      );
      expect(find.byType(RunPopupStepResult), findsNothing);

      await tester.tap(find.text(_steps(1).first.label).first);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunPopupStepResult), findsOneWidget);
      expect(find.byTooltip('Copy'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(_steps(1).first.label).first);
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunPopupStepResult), findsNothing);
    });

    testWidgets('only one box is open at a time', (tester) async {
      final steps = _steps(3, runningIndex: 2);
      await _pumpSmall(tester, RunPopupSteps(steps: steps, results: results));

      await tester.tap(find.text(steps[0].label));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text(steps[1].label));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunPopupStepResult), findsOneWidget);
      // JSON reply shows as indented JSON.
      expect(find.textContaining('"statusCode": 200'), findsOneWidget);
    });

    testWidgets('a running or waiting step does not open', (tester) async {
      final steps = _steps(3, runningIndex: 0);
      await _pumpSmall(tester, RunPopupSteps(steps: steps, results: results));
      await tester.tap(find.text(steps[0].label));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunPopupStepResult), findsNothing);
    });

    testWidgets('a done step with no result has no box', (tester) async {
      final steps = _steps(3, runningIndex: 2);
      await _pumpSmall(tester, RunPopupSteps(steps: steps, results: const {}));
      await tester.tap(find.text(steps[0].label));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(RunPopupStepResult), findsNothing);
    });
  });

  testWidgets('30 steps with long labels fit a small phone', (tester) async {
    await _pumpSmall(tester, RunPopupSteps(steps: _steps(30)));
    expect(tester.takeException(), isNull);
    expect(find.text('Listening…'), findsOneWidget);
  });

  testWidgets('empty program says so', (tester) async {
    await _pumpSmall(tester, const RunPopupSteps(steps: []));
    expect(find.text('This mini-app has no steps yet.'), findsOneWidget);
  });

  testWidgets('long text output scrolls inside its box', (tester) async {
    await _pumpSmall(
      tester,
      RunPopupOutputView(
        output: RunPopupOutput(text: 'word ' * 800),
        showsOnGlasses: false,
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('no phone output points to the glasses', (tester) async {
    await _pumpSmall(
      tester,
      const RunPopupOutputView(output: RunPopupOutput(), showsOnGlasses: true),
    );
    expect(find.text('Shown on your glasses.'), findsOneWidget);
  });

  group('RunPopupFooter', () {
    Future<List<String>> tapFooter(
      WidgetTester tester,
      RunPopupPhase phase,
      String label,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunPopupFooter(
              phase: phase,
              onClose: () => calls.add('close'),
              onStop: () => calls.add('stop'),
              onRunAgain: () => calls.add('again'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(label));
      await tester.pump(const Duration(milliseconds: 300));
      return calls;
    }

    testWidgets('running shows Stop', (tester) async {
      expect(await tapFooter(tester, RunPopupPhase.running, 'Stop'), ['stop']);
    });

    testWidgets('failed offers Retry', (tester) async {
      expect(await tapFooter(tester, RunPopupPhase.failed, 'Retry'), ['again']);
    });

    testWidgets('a failure that Retry cannot fix shows only Close', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunPopupFooter(
              phase: RunPopupPhase.failed,
              canRetry: false,
              onClose: () => calls.add('close'),
              onStop: () => calls.add('stop'),
              onRunAgain: () => calls.add('again'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Retry'), findsNothing);
      await tester.tap(find.text('Close'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, ['close']);
    });

    testWidgets('success offers Run again and Close', (tester) async {
      expect(await tapFooter(tester, RunPopupPhase.succeeded, 'Close'), [
        'close',
      ]);
      expect(find.text('Run again'), findsOneWidget);
    });

    testWidgets('Stop shows a spinner and does nothing while preparing', (
      tester,
    ) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunPopupFooter(
              phase: RunPopupPhase.preparing,
              onClose: () => calls.add('close'),
              onStop: () => calls.add('stop'),
              onRunAgain: () => calls.add('again'),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byType(BaseButton), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      expect(calls, isEmpty);
    });
  });
}
