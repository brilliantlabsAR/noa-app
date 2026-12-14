import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/game/pve_session_fields.dart';

void main() {
  group('prompt', () {
    test('reads prompt only', () {
      expect(pveString({'prompt': 'Your move.'}, 'prompt'), 'Your move.');
      expect(
        pveString({
          'next_prompt': 'ignored',
          'player_prompt': 'ignored',
        }, 'prompt'),
        isNull,
      );
      expect(pveString({}, 'prompt'), isNull);
    });
  });

  group('pveBubbleText', () {
    test(
      'is the scene only — the cue is the placeholder, never the bubble',
      () {
        expect(
          pveBubbleText(carryover: '  Carryover scene. '),
          'Carryover scene.',
        );
        expect(pveBubbleText(carryover: null), '');
      },
    );
  });

  group('nonCombatSceneWithStageDirection', () {
    test('sets scene_setup apart as a stage direction', () {
      expect(
        nonCombatSceneWithStageDirection(
          scene:
              'shuffling a deck of worn playing cards\nWhat do you remember?',
          sceneSetup: 'shuffling a deck of worn playing cards',
        ),
        '*shuffling a deck of worn playing cards*\n\nWhat do you remember?',
      );
    });

    test('drops trailing full stop inside the direction', () {
      expect(
        nonCombatSceneWithStageDirection(
          scene: 'Binky waves.\nHi!',
          sceneSetup: 'Binky waves.',
        ),
        '*Binky waves*\n\nHi!',
      );
    });

    test(
      'leaves the scene alone when there is no setup or it does not lead',
      () {
        expect(
          nonCombatSceneWithStageDirection(scene: 'Hi there?', sceneSetup: ''),
          'Hi there?',
        );
        expect(
          nonCombatSceneWithStageDirection(
            scene: 'Hi there?',
            sceneSetup: 'shuffling cards',
          ),
          'Hi there?',
        );
      },
    );
  });
}
