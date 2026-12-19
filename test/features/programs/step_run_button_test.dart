import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/guided/widgets/step_run_button.dart';

Future<void> _pump(
  WidgetTester tester, {
  required bool running,
  required VoidCallback onRun,
  required VoidCallback onStop,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: StepRunButton(
            isRunning: running,
            onRun: onRun,
            onStop: onStop,
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('idle shows play and runs', (tester) async {
    var runs = 0;
    await _pump(tester, running: false, onRun: () => runs++, onStop: () {});
    expect(tester.getSize(find.byType(StepRunButton)), const Size(40, 40));
    await tester.tap(find.byIcon(Icons.play_circle_outline_rounded));
    expect(runs, 1);
  });

  testWidgets('running shows a stop ring that stops, inside 40 px', (
    tester,
  ) async {
    var stops = 0;
    await _pump(tester, running: true, onRun: () {}, onStop: () => stops++);
    await tester.pump(const Duration(milliseconds: 300));
    final ring = tester.getRect(find.byType(CircularProgressIndicator));
    final box = tester.getRect(find.byType(StepRunButton));
    expect(
      box.contains(ring.topLeft) && box.contains(ring.bottomRight),
      isTrue,
    );
    await tester.tap(find.byIcon(Icons.stop_rounded));
    expect(stops, 1);
  });
}
