import 'package:noa/features/ai_models/services/smart_turn_policy.dart';

/// Developer Tools "Turn patience": how long a pause must last before a
/// confident Smart Turn verdict may end the user's turn.
///
/// Level 1 is the shipped [SmartTurnConfig], unchanged. Higher levels only
/// slow the verdict path — the first probe comes later and more confident
/// verdicts in a row are needed (every level keeps the shipped threshold) —
/// and from level 6 the adaptive floor rises with it so a "maybe done" verdict
/// cannot end the turn before that path does. Resumed speech still voids the
/// pause at every level. The silence floor, lexical hold, hard silence cap,
/// wake hold and barge grace are the same at every level.
abstract final class TurnPatience {
  static const int minLevel = 1;
  static const int maxLevel = 10;
  static const int defaultLevel = 1;

  static int clamp(int level) => level.clamp(minLevel, maxLevel);

  static SmartTurnConfig configFor(int level) => _configs[clamp(level) - 1];

  /// Rough end of a confident pause, counted from the last strong speech
  /// frame (first probe + confirm streak + ~100 ms inference). Label only.
  static String approxEndLabel(int level) => _approxEnd[clamp(level) - 1];

  static const List<String> _approxEnd = [
    '~0.5 s',
    '~0.6 s',
    '~0.75 s',
    '~0.9 s',
    '~1.0 s',
    '~1.15 s',
    '~1.3 s',
    '~1.5 s',
    '~1.75 s',
    '~2.0 s',
  ];

  static const List<SmartTurnConfig> _configs = [
    SmartTurnConfig(),
    SmartTurnConfig(eotConfirmCount: 3),
    SmartTurnConfig(pauseTriggerMs: 384, eotConfirmCount: 3),
    SmartTurnConfig(pauseTriggerMs: 384, eotConfirmCount: 4),
    SmartTurnConfig(pauseTriggerMs: 512, eotConfirmCount: 4),
    SmartTurnConfig(
      pauseTriggerMs: 512,
      eotConfirmCount: 5,
      adaptiveFloorMs: 1300,
    ),
    SmartTurnConfig(
      pauseTriggerMs: 640,
      eotConfirmCount: 5,
      adaptiveFloorMs: 1400,
    ),
    SmartTurnConfig(
      pauseTriggerMs: 768,
      eotConfirmCount: 6,
      adaptiveFloorMs: 1600,
    ),
    SmartTurnConfig(
      pauseTriggerMs: 896,
      eotConfirmCount: 7,
      adaptiveFloorMs: 1800,
    ),
    SmartTurnConfig(
      pauseTriggerMs: 1024,
      eotConfirmCount: 8,
      adaptiveFloorMs: 2000,
    ),
  ];
}
