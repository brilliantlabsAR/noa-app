import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/features/programs/ui/widgets/pixel_dropdown.dart';

const _items = [
  RetroDropdownItem(value: 'en', label: 'English'),
  RetroDropdownItem(value: 'fr', label: 'French'),
];

Future<void> _pump(WidgetTester tester, String? value) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: RetroDropdown<String>(
          value: value,
          items: _items,
          hintText: 'Pick their language',
          onChanged: (_) {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('a String dropdown with nothing picked shows the hint', (
    tester,
  ) async {
    await _pump(tester, null);
    expect(tester.takeException(), isNull);
    expect(find.text('Pick their language'), findsOneWidget);
  });

  testWidgets('a value no item has shows the hint', (tester) async {
    await _pump(tester, 'xx');
    expect(tester.takeException(), isNull);
    expect(find.text('Pick their language'), findsOneWidget);
  });

  testWidgets('closing the screen with the list open frees the screen', (
    tester,
  ) async {
    final show = ValueNotifier(true);
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              ValueListenableBuilder<bool>(
                valueListenable: show,
                builder: (context, visible, _) => visible
                    ? RetroDropdown<String>(
                        items: _items,
                        hintText: 'Pick',
                        onChanged: (_) {},
                      )
                    : const SizedBox.shrink(),
              ),
              const SizedBox(height: 300),
              TextButton(onPressed: () => taps++, child: const Text('Below')),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    show.value = false;
    await tester.pumpAndSettle();
    await tester.tap(find.text('Below'));
    expect(taps, 1);
  });

  testWidgets('a picked value shows its label', (tester) async {
    await _pump(tester, 'fr');
    expect(find.text('French'), findsOneWidget);
    expect(find.text('Pick their language'), findsNothing);
  });
}
