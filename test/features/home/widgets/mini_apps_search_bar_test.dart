import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/home/widgets/mini_apps_search_bar.dart';
import 'package:noa/widgets/global/home_candy_tile.dart';

void main() {
  late TextEditingController controller;
  late FocusNode focusNode;

  setUp(() {
    controller = TextEditingController();
    focusNode = FocusNode();
  });

  tearDown(() {
    controller.dispose();
    focusNode.dispose();
  });

  Widget host({
    required ValueChanged<String> onSearch,
    required VoidCallback onHome,
    ValueChanged<String>? onChanged,
    bool homeHidden = false,
    double width = 320,
  }) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: width,
          child: MiniAppsSearchBar(
            controller: controller,
            focusNode: focusNode,
            hintText: 'Search apps...',
            onChanged: onChanged ?? (_) {},
            onSearch: onSearch,
            onHome: onHome,
            homeHidden: homeHidden,
          ),
        ),
      ),
    ),
  );

  Finder tile(String label) =>
      find.byWidgetPredicate((w) => w is HomeCandyTile && w.label == label);

  testWidgets('🏠 goes home; tiles show no labels', (tester) async {
    var home = 0;
    await tester.pumpWidget(host(onSearch: (_) {}, onHome: () => home++));
    expect(find.text('Home'), findsNothing);
    expect(find.text('Search'), findsNothing);
    await tester.tap(tile('Home'));
    expect(home, 1);
  });

  testWidgets('typing searches; → searches the typed text', (tester) async {
    final changes = <String>[];
    final searches = <String>[];
    await tester.pumpWidget(
      host(onSearch: searches.add, onHome: () {}, onChanged: changes.add),
    );
    await tester.enterText(find.byType(TextField), 'halo');
    expect(changes.last, 'halo');
    await tester.pump();
    await tester.tap(tile('Search'));
    expect(searches, ['halo']);
  });

  testWidgets('→ with nothing typed opens the keyboard', (tester) async {
    final searches = <String>[];
    await tester.pumpWidget(host(onSearch: searches.add, onHome: () {}));
    await tester.tap(tile('Search'));
    await tester.pump();
    expect(searches, isEmpty);
    expect(focusNode.hasFocus, isTrue);
  });

  testWidgets('hidden 🏠 ignores taps and keeps its place', (tester) async {
    var home = 0;
    await tester.pumpWidget(
      host(onSearch: (_) {}, onHome: () => home++, homeHidden: true),
    );
    await tester.pumpAndSettle();
    await tester.tap(tile('Home'), warnIfMissed: false);
    expect(home, 0);
    expect(tester.getSize(tile('Home')).width, HomeCandyTile.width);
  });

  testWidgets('fits a narrow phone', (tester) async {
    await tester.pumpWidget(host(onSearch: (_) {}, onHome: () {}, width: 296));
    expect(tester.takeException(), isNull);
  });

  testWidgets('largest text fits the field', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(3)),
        child: host(onSearch: (_) {}, onHome: () {}, width: 296),
      ),
    );
    await tester.enterText(find.byType(TextField), 'halo reader');
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
