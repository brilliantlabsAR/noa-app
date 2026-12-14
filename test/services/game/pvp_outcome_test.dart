import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/game_session_mapper.dart';
import 'package:noa/services/game/pvp_session_fields.dart';

void main() {
  group('pvpLocalOutcomeIsVictory', () {
    test('win when battle_over and is_winner true', () {
      expect(
        pvpLocalOutcomeIsVictory({'battle_over': 'true', 'is_winner': true}),
        isTrue,
      );
    });

    test('loss when battle_over and is_winner false', () {
      expect(
        pvpLocalOutcomeIsVictory({'battle_over': 'true', 'is_winner': false}),
        isFalse,
      );
    });

    test('null when battle not over', () {
      expect(pvpLocalOutcomeIsVictory({'is_winner': true}), isNull);
    });

    test('win when is_winner is FCM string true', () {
      expect(
        pvpLocalOutcomeIsVictory({'battle_over': 'true', 'is_winner': 'true'}),
        isTrue,
      );
    });

    test('win when your_result is win and is_winner missing', () {
      expect(
        pvpLocalOutcomeIsVictory({'battle_over': 'true', 'your_result': 'win'}),
        isTrue,
      );
    });
  });

  group('pvpCombatResultFromFlat', () {
    test('maps is_winner for pvp_battle_over payloads', () {
      final result = pvpCombatResultFromFlat({
        'battle_over': 'true',
        'is_winner': true,
        'phase': 'round_resolved',
      });
      expect(result['battleOver'], isTrue);
      expect(result['isWinner'], isTrue);
      expect(pvpCombatResultVictory(result), isTrue);
    });
  });
}
