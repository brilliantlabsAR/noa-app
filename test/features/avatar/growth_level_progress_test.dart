import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/utils/growth_level_progress.dart';

void main() {
  test('uses API pointsIntoCurrentLevel + remaining', () {
    final progress = resolveGrowthLevelProgress(
      pointsIntoCurrentLevel: 4.4,
      growthPointsToNextLevel: 15.6,
    );

    expect(progress.isMaxLevel, isFalse);
    expect(progress.pointsIntoCurrentLevel, closeTo(4.4, 0.001));
    expect(progress.levelWindow, closeTo(20, 0.001));
    expect(progress.fraction, closeTo(4.4 / 20, 0.001));
    expect(progress.ratioLabel, '4/20');
  });

  test('without into from API shows empty fill', () {
    final progress = resolveGrowthLevelProgress(growthPointsToNextLevel: 15.6);

    expect(progress.fraction, 0);
    expect(progress.pointsIntoCurrentLevel, 0);
  });

  test('max level shows full bar', () {
    final progress = resolveGrowthLevelProgress(
      pointsIntoCurrentLevel: 12,
      growthPointsToNextLevel: 0,
    );

    expect(progress.isMaxLevel, isTrue);
    expect(progress.fraction, 1);
    expect(progress.ratioLabel, StatCardConstants.maxLevelShort);
  });
}
