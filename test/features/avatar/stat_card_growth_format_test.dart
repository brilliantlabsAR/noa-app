import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/constants/stat_card_constants.dart';
import 'package:noa/features/avatar/utils/stat_card_growth_format.dart';

void main() {
  test('formatGrowthPointsToNextLevelLabel uses soft next-level points', () {
    expect(formatGrowthPointsToNextLevelLabel(45), '45 Growth to next level');
    expect(formatGrowthPointsToNextLevelLabel(8.7), '09 Growth to next level');
    expect(
      formatGrowthPointsToNextLevelLabel(0),
      StatCardConstants.maxLevelReached,
    );
  });
}
