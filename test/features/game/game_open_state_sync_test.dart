import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/providers/game_open_state_sync.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';

final _refProvider = Provider<Ref>((ref) => ref);

void main() {
  test('open PvP replaces relations; unlisted opponents become none', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ref = container.read(_refProvider);
    container.read(pvpRelationsProvider.notifier).state = {
      'old': const PvpRelation(
        opponentId: 'old',
        state: PvpRelationState.yourTurn,
      ),
    };

    applyOpenPvp(ref, {
      'challenges': [
        {
          'state': 'waiting',
          'opponent_id': 'b',
          'challenge_id': 'c-1',
          'session_id': 's-1',
        },
        {'state': 'nonsense', 'opponent_id': 'x'},
      ],
    });

    final relations = container.read(pvpRelationsProvider);
    expect(relations['b']?.state, PvpRelationState.waiting);
    expect(relations['b']?.challengeId, 'c-1');
    expect(relations['old']?.state, PvpRelationState.none);
    expect(relations.containsKey('x'), isFalse);
  });

  test('live rematch beats an unseen result with the same opponent', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ref = container.read(_refProvider);
    final live = {
      'state': 'your_turn',
      'opponent_id': 'b',
      'challenge_id': 'c-2',
    };
    final unseen = {
      'state': 'result_unseen',
      'opponent_id': 'b',
      'challenge_id': 'c-1',
    };

    applyOpenPvp(ref, {
      'challenges': [live, unseen],
    });
    expect(container.read(pvpRelationsProvider)['b']?.challengeId, 'c-2');

    applyOpenPvp(ref, {
      'challenges': [unseen, live],
    });
    expect(container.read(pvpRelationsProvider)['b']?.challengeId, 'c-2');
  });

  test('a blocked opponent the server still lists is skipped', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ref = container.read(_refProvider);
    container.read(safetyProvider.notifier).markBlocked('b');

    applyOpenPvp(ref, {
      'challenges': [
        {'state': 'your_turn', 'opponent_id': 'b', 'challenge_id': 'c-1'},
      ],
    });
    expect(container.read(pvpRelationsProvider).containsKey('b'), isFalse);
  });

  test('open rows name the opponent for non-friend matches', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ref = container.read(_refProvider);

    applyOpenPvp(ref, {
      'challenges': [
        {
          'state': 'your_turn',
          'opponent_id': 'x',
          'challenge_id': 'c-9',
          'opponent_name': 'Stranger',
          'opponent_avatar': 'https://signed/url',
          'opponent_avatar_id': 'av-1',
          'opponent_avatar_version': 3,
        },
        {'state': 'waiting', 'opponent_id': 'y', 'challenge_id': 'c-8'},
      ],
    });
    final profiles = container.read(pvpOpponentProfilesProvider);
    expect(profiles['x']?.name, 'Stranger');
    expect(profiles['x']?.avatarId, 'av-1');
    expect(profiles['x']?.avatarVersion, 3);
    expect(profiles.containsKey('y'), isFalse);
  });

  test('missing challenges list leaves relations alone', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ref = container.read(_refProvider);
    const kept = PvpRelation(opponentId: 'a', state: PvpRelationState.yourTurn);
    container.read(pvpRelationsProvider.notifier).state = {'a': kept};
    applyOpenPvp(ref, const {});
    expect(container.read(pvpRelationsProvider)['a'], kept);
  });
}
