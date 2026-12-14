import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/overlay/widgets/shared/encounter_answer_options.dart';

void main() {
  const options = ['Dead Sea', 'Red Sea', 'Baltic Sea', 'North Sea'];

  Widget host({int? selected, int? correct, ValueChanged<int>? onSelected}) =>
      MaterialApp(
        home: Scaffold(
          body: EncounterAnswerOptions(
            options: options,
            selectedIndex: selected,
            correctIndex: correct,
            maxWidthFactor: 1,
            onSelected: onSelected ?? (_) {},
          ),
        ),
      );

  Color? fillOf(WidgetTester tester, String label) {
    final box = tester.widget<AnimatedContainer>(
      find.ancestor(
        of: find.text(label),
        matching: find.byType(AnimatedContainer),
      ),
    );
    return (box.decoration as BoxDecoration?)?.color;
  }

  testWidgets('a tap reports its index; taps are off once picked', (
    tester,
  ) async {
    final taps = <int>[];
    await tester.pumpWidget(host(onSelected: taps.add));
    await tester.tap(find.text('Red Sea'));
    expect(taps, [1]);

    await tester.pumpWidget(host(selected: 1, onSelected: taps.add));
    await tester.tap(find.text('Baltic Sea'));
    expect(taps, [1]);
  });

  testWidgets('judged wrong: the right one green, the pick red', (
    tester,
  ) async {
    await tester.pumpWidget(host(selected: 1, correct: 0));
    await tester.pumpAndSettle();
    expect(fillOf(tester, 'Dead Sea'), AppColors.success);
    expect(fillOf(tester, 'Red Sea'), AppColors.accent);
    expect(fillOf(tester, 'Baltic Sea'), isNot(AppColors.success));
  });

  testWidgets('judged right: only the pick, green', (tester) async {
    await tester.pumpWidget(host(selected: 2, correct: 2));
    await tester.pumpAndSettle();
    expect(fillOf(tester, 'Baltic Sea'), AppColors.success);
    expect(fillOf(tester, 'Red Sea'), isNot(AppColors.accent));
  });

  testWidgets('wrong with the right one unknown: only the pick, red', (
    tester,
  ) async {
    await tester.pumpWidget(host(selected: 3, correct: -1));
    await tester.pumpAndSettle();
    expect(fillOf(tester, 'North Sea'), AppColors.accent);
    for (final other in options.take(3)) {
      expect(fillOf(tester, other), isNot(AppColors.success));
    }
  });
}
