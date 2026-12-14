import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/game_session_mapper.dart';

void main() {
  group('nonCombatSessionToActionResult', () {
    test('reads the outcome from the last round_history entry', () {
      final result = nonCombatSessionToActionResult({
        'success': true,
        'round_history': [
          {
            'npc_text': 'The river hums with old magic.',
            'encounter_result': 'You listened well.',
            'npc_reaction': 'positive',
            'growth': {'points': 3, 'drivers': <String>[], 'evidence': ''},
            'is_correct': true,
          },
        ],
      });

      expect(result['npcMove'], 'The river hums with old magic.');
      expect(result['summary'], 'You listened well.');
      expect(result['growthPoints'], 3);
      expect(result['isCorrect'], isTrue);
    });

    test('empty npc line when the session has no rounds yet', () {
      final result = nonCombatSessionToActionResult({
        'round_history': <dynamic>[],
      });

      expect(result['npcMove'], '');
      expect(result.containsKey('isCorrect'), isFalse);
    });
  });

  group('nonCombatRoundResultFromFlat', () {
    test('maps FCM flat payload with stringified values', () {
      final result = nonCombatRoundResultFromFlat({
        'npc_text': 'You earned their trust.',
        'growth': '{"points": 2, "drivers": [], "evidence": ""}',
        'is_correct': 'false',
        'correct_option': 'Muhammad Ali',
      });

      expect(result['npcMove'], 'You earned their trust.');
      expect(result['growthPoints'], 2);
      expect(result['isCorrect'], isFalse);
      expect(result['correctOption'], 'Muhammad Ali');
    });

    test('no verdict when is_correct is absent', () {
      final result = nonCombatRoundResultFromFlat({'npc_text': 'Fair enough.'});

      expect(result.containsKey('isCorrect'), isFalse);
    });

    test('nonCombatFlatHasRoundResult is true when npc_text present', () {
      expect(nonCombatFlatHasRoundResult({'npc_text': 'Hello'}), isTrue);
      expect(nonCombatFlatHasRoundResult({'session_id': 'abc'}), isFalse);
    });
  });
}
