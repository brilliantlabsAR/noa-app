import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/avatar/widgets/attributes_my_npcs_section.dart';
import 'package:noa/features/avatar/widgets/my_npc_grid_tile.dart';
import 'package:noa/models/game/player_npc_summary.dart';

const double _width = 400;

PlayerNpcSummary _npc(int i) => PlayerNpcSummary(
  npcId: 'npc-$i',
  name: 'Npc $i',
  speciesForm: 'blob',
  message: 'hi',
  generationStatus: 'pending',
);

Future<void> _pump(WidgetTester tester, List<PlayerNpcSummary> npcs) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [myPlayerNpcsProvider.overrideWith((ref) async => npcs)],
      child: const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: _width,
              child: SingleChildScrollView(child: AttributesMyNpcsSection()),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

List<Rect> _tileRects(WidgetTester tester) => tester
    .widgetList(find.byType(MyNpcGridTile))
    .map((w) => tester.getRect(find.byWidget(w)))
    .toList();

void main() {
  testWidgets('no NPCs shows the how-to copy', (tester) async {
    await _pump(tester, const []);
    expect(find.text(StatCardConstants.myNpcsEmpty), findsOneWidget);
    expect(find.byType(MyNpcGridTile), findsNothing);
  });

  testWidgets('one NPC is centred', (tester) async {
    await _pump(tester, [_npc(1)]);
    final section = tester.getRect(find.byType(AttributesMyNpcsSection));
    final tiles = _tileRects(tester);
    expect(tiles, hasLength(1));
    expect(
      tiles.single.center.dx,
      moreOrLessEquals(section.center.dx, epsilon: 1),
    );
    // Still sized as one cell of a 3-wide grid, not stretched.
    expect(tiles.single.width, lessThan(section.width / 2));
  });

  testWidgets('two NPCs sit side by side, centred', (tester) async {
    await _pump(tester, [_npc(1), _npc(2)]);
    final section = tester.getRect(find.byType(AttributesMyNpcsSection));
    final tiles = _tileRects(tester);
    expect(tiles, hasLength(2));
    expect(tiles[0].top, tiles[1].top);
    expect(tiles[0].right, lessThan(tiles[1].left));
    final pairCentre = (tiles[0].left + tiles[1].right) / 2;
    expect(pairCentre, moreOrLessEquals(section.center.dx, epsilon: 1));
  });

  testWidgets('four NPCs: three in a row, the fourth centred below', (
    tester,
  ) async {
    await _pump(tester, [for (var i = 1; i <= 4; i++) _npc(i)]);
    final section = tester.getRect(find.byType(AttributesMyNpcsSection));
    final tiles = _tileRects(tester);
    expect(tiles, hasLength(4));
    expect(tiles[0].top, tiles[1].top);
    expect(tiles[1].top, tiles[2].top);
    expect(tiles[3].top, greaterThan(tiles[0].bottom));
    expect(tiles[3].center.dx, moreOrLessEquals(section.center.dx, epsilon: 1));
    // Row of three spans the section minus its 20 px side padding.
    expect(tiles[0].left, moreOrLessEquals(section.left + 20, epsilon: 1));
    expect(tiles[2].right, moreOrLessEquals(section.right - 20, epsilon: 1));
  });

  testWidgets('awaiting_name row draws one "??" tile, not an NPC tile', (
    tester,
  ) async {
    await _pump(tester, [
      const PlayerNpcSummary(
        npcId: '',
        name: '??',
        speciesForm: '',
        message: '',
        generationStatus: '',
        shadowId: 's-1',
        status: PlayerNpcSummary.statusAwaitingName,
        origin: 'shadow',
      ),
      _npc(1),
    ]);
    expect(find.byType(WaitingShadowGridTile), findsOneWidget);
    expect(find.byType(MyNpcGridTile), findsOneWidget);
  });
}
