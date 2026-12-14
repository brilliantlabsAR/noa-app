import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/widgets/attributes_my_npcs_section.dart';
import 'package:noa/features/avatar/widgets/my_npc_grid_tile.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/models/game/player_npc_summary.dart';

void main() {
  test('waiting shadow uses the bundled sprite of its shape', () {
    // 'a' = 97 → 97 % 3 = 1; the same id always gets the same shape.
    expect(waitingShadowAssetPath('a'), 'assets/images/shadow/shadow_1.png');
    expect(shadowShapeIndex('a'), shadowShapeIndex('a'));
  });

  test('player-npc/mine awaiting_name row parses as a waiting shadow', () {
    final waiting = PlayerNpcSummary.fromJson({
      'npc_id': null,
      'shadow_id': 's-1',
      'status': 'awaiting_name',
      'name': '??',
      'origin': 'shadow',
      'previous_look': 'a red fox',
    });
    expect(waiting.isAwaitingName, isTrue);
    expect(waiting.npcId, isEmpty);
    expect(waiting.shadowId, 's-1');
    expect(waiting.origin, 'shadow');

    final freed = PlayerNpcSummary.fromJson({
      'npc_id': 'n-1',
      'shadow_id': 's-0',
      'status': 'active',
      'name': 'Fox',
      'origin': 'shadow',
      'generation_status': 'ready',
    });
    expect(freed.isAwaitingName, isFalse);
  });

  testWidgets('"??" tile leads the grid and opens on tap', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 360,
            child: PlayerNpcGrid(
              npcs: const [],
              leading: [
                WaitingShadowGridTile(
                  assetPath: 'assets/images/shadow/shadow_0.png',
                  onTap: () => taps++,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text(WaitingShadowGridTile.name), findsOneWidget);
    await tester.tap(find.text(WaitingShadowGridTile.name));
    expect(taps, 1);
  });
}
