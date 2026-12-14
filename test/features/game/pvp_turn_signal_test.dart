import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/support/pvp_turn_signal.dart';

void main() {
  group('PvpTurnSignal.fromFlat', () {
    test('reads round_resolved turn fields (FCM strings)', () {
      final signal = PvpTurnSignal.fromFlat({
        'type': 'challenge_round_resolved',
        'challenge_id': 'ch-1',
        'session_id': 'ses-1',
        'your_turn': 'true',
        'awaiting_user_id': 'u-2',
        'awaiting_name': 'Rider',
        'narrative': 'The bridge shook.',
        'carryover_text': 'Rider holds the rope.',
      });
      expect(signal.challengeId, 'ch-1');
      expect(signal.sessionId, 'ses-1');
      expect(signal.yourTurn, isTrue);
      expect(signal.awaitingName, 'Rider');
      expect(signal.narrative, 'The bridge shook.');
      expect(signal.carryoverText, 'Rider holds the rope.');
    });

    test('missing or false your_turn is not your turn', () {
      expect(PvpTurnSignal.fromFlat({'your_turn': false}).yourTurn, isFalse);
      expect(PvpTurnSignal.fromFlat({}).yourTurn, isFalse);
    });

    test('reads the turn fields echoed back with the next move', () {
      final signal = PvpTurnSignal.fromFlat({
        'type': 'challenge_round_resolved',
        'event': 'round_resolved',
        'round': '3',
        'phase': 'initiator_turn',
      });
      expect(signal.round, 3);
      expect(signal.phase, 'initiator_turn');
    });

    test('falls back to round_number', () {
      expect(PvpTurnSignal.fromFlat({'round_number': 2}).round, 2);
    });

    test('never takes an action stage as the phase', () {
      // `phase` used to carry the stage; echoing it back would be refused.
      expect(PvpTurnSignal.fromFlat({'phase': 'round_resolved'}).phase, isNull);
      expect(
        PvpTurnSignal.fromFlat({'phase': 'initiator_submitted'}).phase,
        isNull,
      );
      expect(PvpTurnSignal.fromFlat({}).phase, isNull);
    });
  });

  group('PvpTurnSignal.matches', () {
    test('prefers challenge id when both sides have one', () {
      const signal = PvpTurnSignal(challengeId: 'ch-1', sessionId: 'other');
      expect(
        signal.matches(activeChallengeId: 'ch-1', activeSessionId: 'ses-1'),
        isTrue,
      );
      expect(
        signal.matches(activeChallengeId: 'ch-9', activeSessionId: 'other'),
        isFalse,
      );
    });

    test('falls back to session id', () {
      const signal = PvpTurnSignal(sessionId: 'ses-1');
      expect(signal.matches(activeSessionId: 'ses-1'), isTrue);
      expect(signal.matches(activeSessionId: 'ses-2'), isFalse);
    });

    test('never matches without ids', () {
      const signal = PvpTurnSignal();
      expect(
        signal.matches(activeChallengeId: 'ch-1', activeSessionId: 'ses-1'),
        isFalse,
      );
    });
  });
}
