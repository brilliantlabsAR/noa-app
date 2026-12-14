import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/services/standby_coordinator.dart';

/// Mirrors the phone "+XP" burst on the Halo glasses as a short two-frame
/// text flash. All BLE writes stay inside [DisplayController.showXpBurst].
abstract final class XpBurstHaloDisplay {
  static final _log = Logger('XpBurstHaloDisplay');

  /// How long Halo stays awake after a burst shown from standby: the Lua
  /// coin rise plus the coin clip, then [StandbyCoordinator.reenterStandbyAfterGlance].
  static const glanceHold = Duration(seconds: 3);

  /// [encounterActive] mirrors the growth-daily flash guard: never paint over
  /// a live encounter's glass. Returns true when the burst reached the bus.
  static Future<bool> show(
    DisplayController display,
    String text, {
    required bool encounterActive,
  }) async {
    if (encounterActive) {
      _log.fine('Halo XP burst skipped — encounter active');
      return false;
    }
    try {
      return await display.showXpBurst(text);
    } catch (e, st) {
      _log.warning('Halo XP burst failed: $e', e, st);
      return false;
    }
  }

  /// Halo ignores glass packets and its screen is off in standby, so a cue
  /// shown then is lost. Wakes it briefly first. [awake] is false when the
  /// wake was refused (charging sleep, another wake in flight); when
  /// [wokeFromStandby] the caller ends the cycle with
  /// [StandbyCoordinator.reenterStandbyAfterGlance].
  static Future<({bool awake, bool wokeFromStandby})> wakeForBurst(
    StandbyCoordinator standby,
  ) async {
    if (!standby.isInStandby) {
      return (awake: true, wokeFromStandby: false);
    }
    final awake = await standby.wakeForGlance();
    return (awake: awake, wokeFromStandby: awake);
  }
}
