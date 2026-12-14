import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/models/api/user_profile_detail.dart';

void main() {
  group('UserProfileDetail traits from /users/me/', () {
    test('parses growth and rank; ignores legacy trait keys', () {
      final profile = UserProfileDetail.fromJson({
        'userId': 'u1',
        'growth': 1200,
        'growthPointsToNextLevel': 40,
        'rank': 15,
        'strengths': ['Observant', 'Agile', ''],
        'liabilities': ['Grumpy', null],
        'essence': '  urban scavenger  ',
        'theme': 'light',
        'profile': 'A handsome turtle',
        'encounters': 'A crushing defeat...',
      });

      expect(profile.growth, 1200);
      expect(profile.growthPointsToNextLevel, 40);
      expect(profile.rank, 15);
    });

    test('parses character_bio from snake_case and camelCase JSON', () {
      final fromSnake = UserProfileDetail.fromJson({
        'userId': 'u1',
        'character_bio': '  A fierce, battle-hardened monarch who leads with raw, unbridled fury.  ',
      });
      expect(
        fromSnake.characterBio,
        'A fierce, battle-hardened monarch who leads with raw, unbridled fury.',
      );

      final fromCamel = UserProfileDetail.fromJson({
        'userId': 'u1',
        'characterBio': 'A calm strategist.',
      });
      expect(fromCamel.characterBio, 'A calm strategist.');
    });

    test('merge preserves previous traits when next omits them', () {
      const previous = UserProfileDetail(
        userId: 'u1',
        characterBio: 'A fierce monarch.',
        growth: 100,
        rank: 3,
      );
      final next = userProfileDetailFromApiJson({
        'userId': 'u1',
        'name': 'Ada',
      }, mergeWith: previous);

      expect(next.characterBio, 'A fierce monarch.');
      expect(next.growth, 100);
      expect(next.rank, 3);
    });

    test('parses full backend sample with character_bio', () {
      final profile = userProfileDetailFromApiJson({
        'userId': '695126720003e22df3ab',
        'username': 'user19',
        'email': 'user19@example.com',
        'name': "Alex's Hulk",
        'avatarName': "Alex's Hulk",
        'genesisState': 'hatched',
        'isGenesisCompleted': true,
        'growth': 2.1,
        'rank': 9,
        'character_bio': 'A fierce, battle-hardened monarch who leads with raw, unbridled fury.',
        'essence': 'Seeking clarity and self-definition',
        'profile': '',
        'encounters': 'The game awaits a response as the pot sits unclaimed.',
        'growthPointsToNextLevel': 17.9,
        'pointsIntoCurrentLevel': 2.1,
        'level': 1,
        'theme': 'light',
      });

      expect(
        profile.characterBio,
        'A fierce, battle-hardened monarch who leads with raw, unbridled fury.',
      );
      expect(profile.name, "Alex's Hulk");
      expect(profile.level, 1);
      expect(profile.growthPointsToNextLevel, 17.9);
      expect(profile.pointsIntoCurrentLevel, 2.1);
      expect(profile.isGenesisCompleted, isTrue);
    });
  });
}
