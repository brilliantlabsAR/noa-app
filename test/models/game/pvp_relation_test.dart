import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/friend_stats_mapper.dart';
import 'package:noa/features/game/services/pvp_challenge_entry.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

void main() {
  group('PvpRelation.fromPvpObject', () {
    test('reads the per-viewer pvp object', () {
      final r = PvpRelation.fromPvpObject({
        'state': 'waiting',
        'opponent_id': 'rider',
        'challenge_id': 'ch-1',
        'session_id': 's-1',
        'awaiting_name': 'Rider',
      })!;
      expect(r.state, PvpRelationState.waiting);
      expect(r.isWaiting, isTrue);
      expect(r.isActionable, isFalse);
      expect(r.awaitingName, 'Rider');
    });

    test('result_unseen is actionable (opens the result)', () {
      final r = PvpRelation.fromPvpObject({
        'state': 'result_unseen',
        'opponent_id': 'rider',
      })!;
      expect(r.state, PvpRelationState.resultUnseen);
      expect(r.isActionable, isTrue);
      expect(r.isWaiting, isFalse);
    });

    test('unknown state or missing opponent is ignored', () {
      expect(
        PvpRelation.fromPvpObject({'state': 'x', 'opponent_id': 'a'}),
        isNull,
      );
      expect(PvpRelation.fromPvpObject({'state': 'waiting'}), isNull);
    });
  });

  group('PvpRelation.fromEvent', () {
    test('challenge_result_seen clears the badge for that opponent', () {
      final relation = PvpRelation.fromEvent({
        'type': 'challenge_result_seen',
        'challenge_id': 'c1',
        'session_id': 's1',
        'state': 'resolved',
        'your_turn': false,
        'opponent_id': 'u2',
        'actor_user_id': 'u1',
      }, viewerId: 'u1');
      expect(relation?.opponentId, 'u2');
      expect(relation?.state, PvpRelationState.none);
      expect(relation?.challengeId, 'c1');
    });

    test('challenge_result_seen without opponent is ignored', () {
      expect(
        PvpRelation.fromEvent({
          'type': 'challenge_result_seen',
          'challenge_id': 'c1',
        }, viewerId: 'u1'),
        isNull,
      );
    });

    Map<String, dynamic> turn({
      required bool yourTurn,
      String phase = 'initiator_turn',
    }) => {
      'challenger_id': 'me',
      'defender_id': 'rider',
      'challenge_id': 'ch-1',
      'session_id': 's-1',
      'your_turn': yourTurn,
      'phase': phase,
      'awaiting_name': 'Rider',
    };

    test('your_turn → actionable, opponent is the other participant', () {
      final r = PvpRelation.fromEvent(
        turn(yourTurn: true),
        viewerId: 'me',
        type: 'challenge_turn',
      )!;
      expect(r.opponentId, 'rider');
      expect(r.state, PvpRelationState.yourTurn);
    });

    test('not your turn → waiting (defender side)', () {
      final r = PvpRelation.fromEvent(
        turn(yourTurn: false),
        viewerId: 'rider',
        type: 'challenge_round_resolved',
      )!;
      expect(r.opponentId, 'me');
      expect(r.state, PvpRelationState.waiting);
    });

    test('pending phase → received for defender, sent for challenger', () {
      final flat = turn(yourTurn: true, phase: 'pending');
      expect(
        PvpRelation.fromEvent(flat, viewerId: 'rider')!.state,
        PvpRelationState.challengeReceived,
      );
      expect(
        PvpRelation.fromEvent(flat, viewerId: 'me')!.state,
        PvpRelationState.challengeSent,
      );
    });

    test('terminal types and phase over end the relation', () {
      expect(
        PvpRelation.fromEvent(
          turn(yourTurn: true),
          viewerId: 'me',
          type: 'challenge_cancelled',
        )!.state,
        PvpRelationState.none,
      );
      expect(
        PvpRelation.fromEvent(
          turn(yourTurn: false, phase: 'over'),
          viewerId: 'me',
        )!.state,
        PvpRelationState.none,
      );
    });

    test(
      'the event\'s own state wins: challenge_result stays result_unseen',
      () {
        final r = PvpRelation.fromEvent(
          {...turn(yourTurn: false, phase: 'over'), 'state': 'result_unseen'},
          viewerId: 'me',
          type: 'challenge_result',
        )!;
        expect(r.state, PvpRelationState.resultUnseen);
        expect(r.opponentId, 'rider');
        expect(r.challengeId, 'ch-1');
      },
    );

    test('an unknown state falls back to the turn fields', () {
      expect(
        PvpRelation.fromEvent({
          ...turn(yourTurn: true),
          'state': 'nonsense',
        }, viewerId: 'me')!.state,
        PvpRelationState.yourTurn,
      );
    });

    test('legacy payload without participants or your_turn is ignored', () {
      expect(
        PvpRelation.fromEvent({'challenge_id': 'c'}, viewerId: 'me'),
        isNull,
      );
      expect(
        PvpRelation.fromEvent({
          'challenger_id': 'me',
          'defender_id': 'rider',
        }, viewerId: 'me'),
        isNull,
      );
      expect(
        PvpRelation.fromEvent(turn(yourTurn: true), viewerId: 'stranger'),
        isNull,
      );
    });
  });

  group('applyPvpRelationsToChallengeCounts', () {
    const rider = FriendSearchUser(
      userId: 'rider',
      username: 'rider',
      challengeCount: 1,
    );
    const other = FriendSearchUser(
      userId: 'other',
      username: 'other',
      challengeCount: 1,
    );

    test('waiting clears the gateway count; unknown users keep theirs', () {
      final out = applyPvpRelationsToChallengeCounts(
        [rider, other],
        {
          'rider': const PvpRelation(
            opponentId: 'rider',
            state: PvpRelationState.waiting,
          ),
        },
      );
      expect(out[0].challengeCount, 0);
      expect(out[1].challengeCount, 1);
    });

    test('your turn lights the nudge', () {
      final out = applyPvpRelationsToChallengeCounts(
        [rider.withChallengeCount(0)],
        {
          'rider': const PvpRelation(
            opponentId: 'rider',
            state: PvpRelationState.yourTurn,
          ),
        },
      );
      expect(out.single.challengeCount, 1);
    });
  });

  group('pvpOpeningScene', () {
    test('joins scene and narration', () {
      expect(
        pvpOpeningScene(carryoverText: 'Scene.', moveNarration: 'Move.'),
        'Scene.\nMove.',
      );
    });

    test('skips narration already in challenge_created carryover', () {
      expect(
        pvpOpeningScene(carryoverText: 'Scene.\nMove.', moveNarration: 'Move.'),
        'Scene.\nMove.',
      );
    });

    test('null when both empty; narration alone otherwise', () {
      expect(pvpOpeningScene(carryoverText: ' ', moveNarration: null), isNull);
      expect(pvpOpeningScene(moveNarration: 'Move.'), 'Move.');
    });
  });

  group('pvpLastChallengeRawFromState', () {
    final data = <String, dynamic>{
      'narrative': 'The bridge shook.',
      'carryover_text': 'Rider holds the rope.',
      'prompt': 'What do you do?',
    };
    const challenge = {
      'challenge_id': 'ch-1',
      'challenger_id': 'rider',
      'defender_id': 'me',
      'session_id': 's-1',
    };
    const session = {'session_id': 's-1', 'round': 2};

    test('your turn → challenge_turn entry', () {
      final raw = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.yourTurn,
          challengeId: 'ch-1',
        ),
        data: data,
        challenge: challenge,
        session: session,
      )!;
      expect(raw['type'], 'challenge_turn');
      expect(raw['session_id'], 's-1');
      expect(raw['prompt'], 'What do you do?');
      expect(raw['round'], 2);
    });

    test('your turn → carries the server phase (move POST needs it)', () {
      final raw = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.yourTurn,
          challengeId: 'ch-1',
        ),
        data: {
          ...data,
          'pvp': {'phase': 'initiator_turn'},
        },
        challenge: challenge,
        session: {...session, 'phase': 'responder_turn'},
      )!;
      // Session wins over the pvp view.
      expect(raw['phase'], 'responder_turn');

      final fromPvpOnly = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.yourTurn,
          challengeId: 'ch-1',
        ),
        data: {
          ...data,
          'pvp': {'phase': 'responder_turn'},
        },
        challenge: challenge,
        session: session,
      )!;
      expect(fromPvpOnly['phase'], 'responder_turn');
    });

    test('your turn as responder → the opponent move joins the scene', () {
      final raw = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.yourTurn,
          challengeId: 'ch-1',
        ),
        data: {...data, 'move_narration': 'Rider swings at the rope.'},
        challenge: challenge,
        session: session,
      )!;
      expect(
        raw['carryover_text'],
        'Rider holds the rope.\nRider swings at the rope.',
      );
    });

    test('challenge received → challenger name + avatar as opponent', () {
      final raw = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.challengeReceived,
          challengeId: 'ch-1',
        ),
        data: data,
        challenge: {
          ...challenge,
          'challenger_name': 'Night Rider',
          'defender_name': 'My Hulk',
          'challenger_avatar': 'https://x/rider.png',
          'defender_avatar': 'https://x/me.png',
        },
        session: session,
      )!;
      expect(raw['type'], 'challenge_created');
      expect(raw['challenger_name'], 'Night Rider');
      expect(raw['opponent_avatar_url'], 'https://x/rider.png');
    });

    test('challenge received → scene + move narration as carryover', () {
      final raw = pvpLastChallengeRawFromState(
        effective: const PvpRelation(
          opponentId: 'rider',
          state: PvpRelationState.challengeReceived,
          challengeId: 'ch-1',
        ),
        data: {...data, 'move_narration': 'Rider yanks hard.'},
        challenge: challenge,
        session: session,
      )!;
      expect(raw['carryover_text'], 'Rider holds the rope.\nRider yanks hard.');
    });

    test('result unseen → challenge_result entry, win from winner_id', () {
      Map<String, dynamic> resultFor(String winnerId) =>
          pvpLastChallengeRawFromState(
            effective: const PvpRelation(
              opponentId: 'rider',
              state: PvpRelationState.resultUnseen,
              challengeId: 'ch-1',
            ),
            data: {...data, 'narrative': 'The rope snaps.', 'taunt': 'GG.'},
            challenge: challenge,
            session: {...session, 'winner_id': winnerId},
          )!;

      final won = resultFor('me');
      expect(won['type'], 'challenge_result');
      expect(won['battle_over'], isTrue);
      expect(won['is_winner'], isTrue);
      expect(won['narrative'], 'The rope snaps.');
      expect(won['taunt'], 'GG.');
      expect(pvpLocalOutcomeIsVictory(won), isTrue);

      final lost = resultFor('rider');
      expect(lost['is_winner'], isFalse);
      expect(pvpLocalOutcomeIsVictory(lost), isFalse);
    });

    test('waiting → no entry', () {
      expect(
        pvpLastChallengeRawFromState(
          effective: const PvpRelation(
            opponentId: 'rider',
            state: PvpRelationState.waiting,
            challengeId: 'ch-1',
          ),
          data: data,
          challenge: challenge,
          session: session,
        ),
        isNull,
      );
    });
  });

  group('gateway pvp object', () {
    const pvp = <String, dynamic>{
      'state': 'your_turn',
      'phase': 'initiator_turn',
      'challenge_id': 'ch-1',
      'session_id': 's-1',
      'opponent_id': 'rider',
      'challenge_text': 'Race to the bridge',
    };

    test('isPvpObject tells a pvp object from a notification payload', () {
      expect(PvpRelation.isPvpObject(pvp), isTrue);
      expect(
        PvpRelation.isPvpObject({'type': 'challenge_turn', ...pvp}),
        isFalse,
      );
      expect(PvpRelation.isPvpObject(const {}), isFalse);
    });

    test('friend stats pvp object is not an incoming-challenge preview', () {
      expect(parseLastChallengeData(pvp), isNull);
    });

    test('map user parses pvp.state and keeps it through presence JSON', () {
      final user = FriendSearchUser.fromJson({
        'userId': 'rider',
        'username': 'rider',
        'challengeCount': 0,
        'pvp': {'state': 'waiting', 'opponent_id': 'rider'},
      });
      expect(user.pvpState, 'waiting');
      final roundTrip = FriendSearchUser.fromJson(user.toPresenceJson());
      expect(roundTrip.pvpState, 'waiting');
      expect(user.presenceIdentityEquals(roundTrip), isTrue);
    });

    test('server pvp state keeps its count over a stale event relation', () {
      const serverRow = FriendSearchUser(
        userId: 'rider',
        username: 'rider',
        challengeCount: 1,
        pvpState: 'your_turn',
      );
      final out = applyPvpRelationsToChallengeCounts(
        [serverRow],
        {
          'rider': const PvpRelation(
            opponentId: 'rider',
            state: PvpRelationState.waiting,
          ),
        },
      );
      expect(out.single.challengeCount, 1);
    });
  });

  group('contract compat', () {
    test('pvpActionEvent reads event, falls back to legacy phase', () {
      expect(
        pvpActionEvent({
          'event': 'initiator_submitted',
          'phase': 'responder_turn',
        }),
        'initiator_submitted',
      );
      expect(pvpActionEvent({'phase': 'round_resolved'}), 'round_resolved');
      expect(
        pvpActionEvent({'event': 'pvp_action_complete', 'phase': 'over'}),
        isNull,
      );
    });

    test('pvpScoreWins reads recipient-side you/them', () {
      final wins = pvpScoreWins({
        'score': {'you': 1, 'them': 2, 'wins_needed': 2},
      });
      expect(wins.player, 1);
      expect(wins.opponent, 2);
    });

    test('pvpYourTurnOrNull distinguishes absent from false', () {
      expect(pvpYourTurnOrNull({}), isNull);
      expect(pvpYourTurnOrNull({'your_turn': false}), isFalse);
    });
  });
}
