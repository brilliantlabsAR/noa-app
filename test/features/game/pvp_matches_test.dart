import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/models/pvp_avatar_event.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_friend_row.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';

FriendSearchUser _friend(String id, String name, {Map<String, dynamic>? pvp}) {
  return FriendSearchUser.fromJson({
    'userId': id,
    'username': name.toLowerCase(),
    'name': name,
    'isGenesisCompleted': true,
    'pvp': ?pvp,
  });
}

Map<String, dynamic> _pvp(String opponentId, String state) => {
  'state': state,
  'opponent_id': opponentId,
  'challenge_id': 'c-$opponentId',
};

List<PvpMatch> _matches(
  List<FriendSearchUser> friends, {
  Map<String, PvpRelation> live = const {},
}) {
  final container = ProviderContainer(
    overrides: [pvpFriendsProvider.overrideWithValue(AsyncData(friends))],
  );
  addTearDown(container.dispose);
  container.read(pvpRelationsProvider.notifier).state = live;
  return container.read(pvpMatchesProvider);
}

void main() {
  group('FriendSearchUser pvp', () {
    test('the full pvp object becomes a relation', () {
      final f = _friend('zayn', 'Zayn', pvp: _pvp('zayn', 'your_turn'));
      expect(f.pvpState, 'your_turn');
      expect(f.pvpRelation?.state, PvpRelationState.yourTurn);
      expect(f.pvpRelation?.challengeId, 'c-zayn');
    });

    test('no pvp object → no relation', () {
      expect(_friend('a', 'A').pvpRelation, isNull);
    });
  });

  group('pvpMatchesProvider', () {
    test('lists live matches, the ones waiting on the player first', () {
      final matches = _matches([
        _friend('amy', 'Amy', pvp: _pvp('amy', 'waiting')),
        _friend('bo', 'Bo'),
        _friend('zayn', 'Zayn', pvp: _pvp('zayn', 'your_turn')),
        _friend('cy', 'Cy', pvp: _pvp('cy', 'none')),
      ]);
      expect(matches.map((m) => m.opponent.userId), ['zayn', 'amy']);
      expect(matches.first.needsPlayer, isTrue);
    });

    test('a live event beats the friends list snapshot', () {
      final matches = _matches(
        [_friend('zayn', 'Zayn', pvp: _pvp('zayn', 'waiting'))],
        live: {
          'zayn': const PvpRelation(
            opponentId: 'zayn',
            state: PvpRelationState.yourTurn,
            challengeId: 'c-zayn',
          ),
        },
      );
      expect(matches.single.relation.state, PvpRelationState.yourTurn);
    });

    test('a match that ended live disappears', () {
      final matches = _matches(
        [_friend('zayn', 'Zayn', pvp: _pvp('zayn', 'your_turn'))],
        live: {
          'zayn': const PvpRelation(
            opponentId: 'zayn',
            state: PvpRelationState.none,
          ),
        },
      );
      expect(matches, isEmpty);
    });
  });

  test('only matches waiting on the player become avatar events', () {
    final events = pvpAvatarEvents(
      _matches([
        _friend('amy', 'Amy', pvp: _pvp('amy', 'waiting')),
        _friend('zayn', 'Zayn', pvp: _pvp('zayn', 'your_turn')),
        _friend('kim', 'Kim', pvp: _pvp('kim', 'challenge_received')),
      ]),
    );
    expect(events.map((e) => e.id), ['kim', 'zayn']);
    expect(events.every((e) => e.needsPlayer), isTrue);
    expect(events.last.calloutLabel, 'Your turn\nvs Zayn');
    expect(events.first.subtitle, 'Challenged you');
  });

  group('rows and tabs on a small phone', () {
    Future<void> pumpSmall(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(padding: const EdgeInsets.all(16), child: child),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a long-named friend with a turn fits and offers Play', (
      tester,
    ) async {
      await pumpSmall(
        tester,
        PlayHubFriendRow(
          friend: _friend('z', 'Zayn With A Very Long Display Name Indeed'),
          status: PlayHubMatchStatus.of(
            const PvpRelation(
              opponentId: 'z',
              state: PvpRelationState.yourTurn,
            ),
          ),
          onTap: () {},
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Your turn'), findsOneWidget);
    });

    testWidgets('no match → Challenge chip, no status line', (tester) async {
      await pumpSmall(
        tester,
        PlayHubFriendRow(
          friend: _friend('b', 'Bo'),
          status: PlayHubMatchStatus.idle,
          onTap: () {},
        ),
      );
      expect(find.text('Challenge'), findsOneWidget);
      expect(find.text('Your turn'), findsNothing);
    });
  });
}
