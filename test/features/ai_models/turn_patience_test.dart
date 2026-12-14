import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/services/smart_turn_policy.dart';
import 'package:noa/features/ai_models/services/turn_patience.dart';

void main() {
  const shipped = SmartTurnConfig();

  test('level 1 is the shipped Smart Turn config', () {
    final l1 = TurnPatience.configFor(1);
    expect(l1.eotThreshold, shipped.eotThreshold);
    expect(l1.eotConfirmCount, shipped.eotConfirmCount);
    expect(l1.pauseTriggerMs, shipped.pauseTriggerMs);
    expect(l1.adaptiveFloorMs, shipped.adaptiveFloorMs);
    expect(TurnPatience.defaultLevel, 1);
  });

  test('levels only ever get more patient', () {
    for (var level = 2; level <= TurnPatience.maxLevel; level++) {
      final prev = TurnPatience.configFor(level - 1);
      final cur = TurnPatience.configFor(level);
      expect(cur.eotThreshold, greaterThanOrEqualTo(prev.eotThreshold));
      expect(cur.eotConfirmCount, greaterThanOrEqualTo(prev.eotConfirmCount));
      expect(cur.pauseTriggerMs, greaterThanOrEqualTo(prev.pauseTriggerMs));
      expect(cur.adaptiveFloorMs, greaterThanOrEqualTo(prev.adaptiveFloorMs));
    }
  });

  test('silence floor, lexical floor and the rest stay shipped', () {
    for (
      var level = TurnPatience.minLevel;
      level <= TurnPatience.maxLevel;
      level++
    ) {
      final cfg = TurnPatience.configFor(level);
      expect(cfg.maxSilenceMs, shipped.maxSilenceMs);
      expect(cfg.lexicalFloorMs, shipped.lexicalFloorMs);
      expect(cfg.adaptiveFloorP, shipped.adaptiveFloorP);
      expect(cfg.reevalIntervalMs, shipped.reevalIntervalMs);
      expect(cfg.probeTimeoutMs, shipped.probeTimeoutMs);
      expect(cfg.adaptiveFloorMs, lessThanOrEqualTo(cfg.maxSilenceMs));
    }
  });

  test('out-of-range levels clamp', () {
    expect(TurnPatience.clamp(0), TurnPatience.minLevel);
    expect(TurnPatience.clamp(42), TurnPatience.maxLevel);
  });
}
