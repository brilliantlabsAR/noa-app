import 'package:noa/features/avatar/constants/stat_card_constants.dart';

/// Within-level Growth bar values for Attributes.
///
/// Level math lives in narrative / noaapi. Flutter only combines API fields:
/// `pointsIntoCurrentLevel` + `growthPointsToNextLevel`.
class GrowthLevelProgress {
  const GrowthLevelProgress({
    required this.pointsIntoCurrentLevel,
    required this.pointsToNextLevel,
    required this.levelWindow,
    required this.fraction,
    required this.isMaxLevel,
  });

  final double pointsIntoCurrentLevel;
  final double pointsToNextLevel;
  final double levelWindow;
  final double fraction;
  final bool isMaxLevel;

  /// Hero ratio label, e.g. `4/20` or `MAX`.
  String get ratioLabel {
    if (isMaxLevel) {
      return StatCardConstants.maxLevelShort;
    }
    return '${pointsIntoCurrentLevel.round()}/${levelWindow.round()}';
  }
}

/// Builds bar progress from API into + remaining only (no client level math).
GrowthLevelProgress resolveGrowthLevelProgress({
  double? pointsIntoCurrentLevel,
  required double growthPointsToNextLevel,
}) {
  final remaining = growthPointsToNextLevel
      .clamp(0, double.infinity)
      .toDouble();

  if (remaining <= 0) {
    final into = (pointsIntoCurrentLevel ?? 0)
        .clamp(0, double.infinity)
        .toDouble();
    return GrowthLevelProgress(
      pointsIntoCurrentLevel: into,
      pointsToNextLevel: 0,
      levelWindow: into > 0 ? into : 1.0,
      fraction: 1,
      isMaxLevel: true,
    );
  }

  if (pointsIntoCurrentLevel == null) {
    return GrowthLevelProgress(
      pointsIntoCurrentLevel: 0,
      pointsToNextLevel: remaining,
      levelWindow: remaining > 0 ? remaining : 1.0,
      fraction: 0,
      isMaxLevel: false,
    );
  }

  final into = pointsIntoCurrentLevel.clamp(0, double.infinity).toDouble();
  final window = into + remaining;
  final safeWindow = window > 0 ? window : 1.0;
  return GrowthLevelProgress(
    pointsIntoCurrentLevel: into,
    pointsToNextLevel: remaining,
    levelWindow: safeWindow,
    fraction: (into / safeWindow).clamp(0.0, 1.0).toDouble(),
    isMaxLevel: false,
  );
}
