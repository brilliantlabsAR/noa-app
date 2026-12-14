import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';

void main() {
  group('pvpFlatHasTurnResumeBootstrap', () {
    test('true when challenge_id and session_id present', () {
      expect(
        pvpFlatHasTurnResumeBootstrap({
          'challenge_id': 'c1',
          'session_id': 's1',
        }),
        isTrue,
      );
    });

    test('true without narrative (payload-first routing only)', () {
      expect(
        pvpFlatHasTurnResumeBootstrap({
          'challenge_id': 'c1',
          'session_id': 's1',
          'round': 2,
        }),
        isTrue,
      );
    });
  });

  group('pvpFlatHasCombatResult', () {
    test('true for initiator_submitted with carryover_text', () {
      expect(
        pvpFlatHasCombatResult({
          'phase': 'initiator_submitted',
          'carryover_text': 'Score tight.',
        }),
        isTrue,
      );
    });

    test('false for initiator_submitted without carryover_text', () {
      expect(pvpFlatHasCombatResult({'phase': 'initiator_submitted'}), isFalse);
    });
  });

  group('expandPvpInboxAvatars', () {
    Map<String, dynamic> result({String? userId, String? opponentId}) => {
      'challenger_id': 'ch',
      'defender_id': 'de',
      'user_id': ?userId,
      'opponent_id': ?opponentId,
      'avatars': {'challenger_avatar': 'ch.png', 'defender_avatar': 'de.png'},
      // Challenger-first value some rows already carry.
      'opponent_avatar_url': 'ch.png',
    };

    test('challenger viewer gets the defender avatar', () {
      final map = result(userId: 'ch', opponentId: 'de');
      expandPvpInboxAvatars(map);
      expect(map['opponent_avatar_url'], 'de.png');
    });

    test(
      'defender viewer gets the challenger avatar (opponent_id = challenger)',
      () {
        final map = result(opponentId: 'ch');
        expandPvpInboxAvatars(map);
        expect(map['opponent_avatar_url'], 'ch.png');
      },
    );

    test('user_id alone does not decide the role', () {
      final map = result(userId: 'ch');
      expandPvpInboxAvatars(map);
      expect(map['opponent_avatar_url'], 'ch.png');
    });

    test('unknown role keeps the existing value', () {
      final map = result();
      expandPvpInboxAvatars(map);
      expect(map['opponent_avatar_url'], 'ch.png');
    });
  });

  group('pvpEncounterPayloadFromResultInbox', () {
    // Quiz draw push: no avatars block and no @name in the body.
    final drawPush = {
      'type': 'challenge_result',
      'draw': true,
      'opponent_id': 'u2',
      'opponent_name': 'Sam',
      'body': 'You both answered the same. Tap to see the trivia battle.',
    };

    test('uses the looked-up avatar instead of the embryo', () {
      final payload = pvpEncounterPayloadFromResultInbox(
        drawPush,
        opponentAvatarUrl: 'https://cdn/u2.png',
      );
      expect(payload.opponent.imageUrl, 'https://cdn/u2.png');
    });

    test('names the opponent from opponent_name when the body has none', () {
      final payload = pvpEncounterPayloadFromResultInbox(drawPush);
      expect(payload.opponent.name, 'Sam');
    });
  });
}
