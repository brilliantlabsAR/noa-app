import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/npc_creator_name_provider.dart';
import 'package:noa/features/world/widgets/npc_creator_line.dart';

Future<void> _pump(WidgetTester tester, {String? name, String me = 'me'}) {
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        userIdProvider.overrideWithValue(me),
        npcCreatorNameProvider('maker').overrideWith((ref) async => name),
      ],
      child: const MaterialApp(
        home: Scaffold(
          body: NpcCreatorLine(creatorId: 'maker', fontSize: 10, topGap: 4),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets("another player's NPC names its creator", (tester) async {
    await _pump(tester, name: 'Alex');
    await tester.pump();
    expect(find.text('Created by Alex'), findsOneWidget);
  });

  testWidgets('no line on your own NPC', (tester) async {
    await _pump(tester, name: 'Me', me: 'maker');
    await tester.pump();
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('no line when the creator cannot be read', (tester) async {
    await _pump(tester);
    await tester.pump();
    expect(find.byType(Text), findsNothing);
  });
}
