import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';

void main() {
  test('parses soft growth fields from profile', () {
    final profile = userProfileDetailFromApiJson({
      'userId': 'a1b2c3d4e5f60718293a',
      'username': 'user13',
      'email': 'user13@example.com',
      'growth': 344.36,
      'growthPointsToNextLevel': 15.6,
      'pointsIntoCurrentLevel': 4.4,
      'level': 1,
      'userOnboardingStep': 10,
      'isUserOnboarded': true,
      'genesisState': 'hatched',
      'genesisOnboardingStep': 9,
    });

    expect(profile.userId, 'a1b2c3d4e5f60718293a');
    expect(profile.growth, closeTo(344.36, 0.001));
    expect(profile.growthPointsToNextLevel, closeTo(15.6, 0.001));
    expect(profile.pointsIntoCurrentLevel, closeTo(4.4, 0.001));
    expect(profile.resolvedPointsIntoCurrentLevel, closeTo(4.4, 0.001));
    expect(profile.resolvedGrowthPointsToNextLevel, closeTo(15.6, 0.001));
    expect(profile.level, 1);
  });
}
