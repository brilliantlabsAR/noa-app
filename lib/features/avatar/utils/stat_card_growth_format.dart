import 'package:noa/features/avatar/constants/stat_card_constants.dart';

/// Growth header number (e.g. `45`, `111`).
String formatStatCardGrowth(double growth) {
  final rounded = growth.round();
  if (rounded >= 100) {
    return rounded.toString();
  }
  return rounded.toString().padLeft(2, '0');
}

/// Footer label from remaining-to-next points.
String formatGrowthPointsToNextLevelLabel(double growthPointsToNextLevel) {
  if (growthPointsToNextLevel <= 0) {
    return StatCardConstants.maxLevelReached;
  }
  final label = formatStatCardGrowth(growthPointsToNextLevel);
  return '$label Growth to next level';
}
