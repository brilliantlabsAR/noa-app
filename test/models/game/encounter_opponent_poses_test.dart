import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/game/encounter_models.dart';

void main() {
  group('EncounterOpponent poses', () {
    test('flat pose → url map', () {
      final poses = EncounterOpponent.posesFromJson({
        'happy_bust': 'https://cdn/x/happy.png',
        'win': 'https://cdn/x/win.png',
        ' ': 'https://cdn/x/ignored.png',
        'lose': '',
      });
      expect(poses, {
        'happy_bust': 'https://cdn/x/happy.png',
        'win': 'https://cdn/x/win.png',
      });
    });

    test('sized form picks medium first', () {
      final poses = EncounterOpponent.posesFromJson({
        'happy_bust': {
          'small': 'https://cdn/x/happy-s.png',
          'medium': 'https://cdn/x/happy-m.png',
        },
        'lose': {'large': 'https://cdn/x/lose-l.png'},
      });
      expect(poses['happy_bust'], 'https://cdn/x/happy-m.png');
      expect(poses['lose'], 'https://cdn/x/lose-l.png');
    });

    test('missing or malformed poses → empty, never a throw', () {
      expect(EncounterOpponent.posesFromJson(null), isEmpty);
      expect(EncounterOpponent.posesFromJson('nope'), isEmpty);
      expect(EncounterOpponent.posesFromJson({'win': 42}), isEmpty);
    });

    test('fromJson reads every key the API has used for poses', () {
      for (final key in ['avatarPoses', 'avatar_poses', 'poses']) {
        final opponent = EncounterOpponent.fromJson({
          'name': 'Quill',
          key: {'win': 'https://cdn/x/win.png'},
        });
        expect(opponent.poseUrl(EncounterOpponent.poseWin), isNotNull);
        expect(opponent.poseUrl(EncounterOpponent.poseLose), isNull);
      }
    });

    test('an opponent without poses answers null for every pose', () {
      final opponent = EncounterOpponent.fromJson({'name': 'Quill'});
      expect(opponent.poses, isEmpty);
      expect(opponent.poseUrl(EncounterOpponent.poseHappyBust), isNull);
    });

    test('withPoses keeps every other field', () {
      final base = EncounterOpponent.fromJson({
        'name': 'Quill',
        'imageUrl': 'https://cdn/x/base.png',
        'challengeName': 'Riddle',
      });
      final filled = base.withPoses({'win': 'https://cdn/x/win.png'});
      expect(filled.name, 'Quill');
      expect(filled.imageUrl, 'https://cdn/x/base.png');
      expect(filled.challengeName, 'Riddle');
      expect(filled.poseUrl(EncounterOpponent.poseWin), isNotNull);
      expect(base.poses, isEmpty);
    });
  });
}
