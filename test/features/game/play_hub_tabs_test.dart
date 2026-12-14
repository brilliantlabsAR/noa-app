import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/providers/play_hub_pending_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_tabs.dart';

void main() {
  Future<List<PlayHubTab>> pump(
    WidgetTester tester, {
    double width = 400,
  }) async {
    final picked = <PlayHubTab>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playHubFriendsPendingProvider.overrideWithValue(true),
          playHubChatsPendingProvider.overrideWithValue(true),
          playHubConnectionsPendingProvider.overrideWithValue(false),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: PlayHubTabs(
                  selected: PlayHubTab.friends,
                  onSelected: picked.add,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return picked;
  }

  testWidgets('every word is whole and all three are the same size', (
    tester,
  ) async {
    await pump(tester);
    final sizes = <double?>{};
    for (final word in ['Friends', 'Chats', 'Connections']) {
      final text = tester.widget<Text>(find.text(word));
      expect(text.overflow, isNull);
      sizes.add(text.style?.fontSize);
    }
    expect(sizes, hasLength(1));
  });

  testWidgets('a narrow phone keeps them on one row without overflow', (
    tester,
  ) async {
    await pump(tester, width: 280);
    expect(tester.takeException(), isNull);
    final ys = {
      for (final word in ['Friends', 'Chats', 'Connections'])
        tester.getCenter(find.text(word)).dy.round(),
    };
    expect(ys, hasLength(1));
  });

  testWidgets('tapping another tab selects it; the current one does nothing', (
    tester,
  ) async {
    final picked = await pump(tester);
    await tester.tap(find.text('Friends'));
    await tester.tap(find.text('Chats'));
    await tester.pump();
    expect(picked, [PlayHubTab.chats]);
  });

  testWidgets('tabs are at least 44 px tall and labelled for screen readers', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(
      tester.getSize(find.bySemanticsLabel('Friends, new')).height,
      greaterThanOrEqualTo(44),
    );
    expect(find.bySemanticsLabel('Chats, new'), findsOneWidget);
    expect(find.bySemanticsLabel('Connections'), findsOneWidget);
    handle.dispose();
  });
}
