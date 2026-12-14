import 'package:noa/core/utils/halo_battery_status_parser.dart';

/// True when a Halo firmware update (OTA) may start: battery at or above
/// [HaloOtaBatteryGate.minPercent], or Halo is on the charger.
///
/// Unknown battery ([percent] null) is blocked unless [charging] is known.
/// Only OTA (and deep sleep) care about battery — connect / setup never do.
bool canStartHaloFirmwareUpdate(int? percent, bool charging) {
  if (charging) {
    return true;
  }
  return percent != null && percent >= HaloOtaBatteryGate.minPercent;
}

/// Copy and REPL helpers for the Halo OTA battery rule.
abstract final class HaloOtaBatteryGate {
  HaloOtaBatteryGate._();

  static const int minPercent = 20;

  static const String checkingMessage = 'Checking battery…';

  /// One-line REPL query (PATH A, no Lua running) → `"<level>,<charging>"`.
  static const String replBatteryCommand =
      'local a,b=pcall(frame.battery_level) '
      'local c,d=pcall(frame.battery_charging) '
      "print((a and type(b)=='number' and b or -1)..','..tostring(c and d==true))";

  /// Why the update is blocked, or null when it may start.
  static String? blockedMessage(int? percent, bool charging) {
    if (canStartHaloFirmwareUpdate(percent, charging)) {
      return null;
    }
    if (percent == null) {
      return checkingMessage;
    }
    return 'Halo is at $percent%. Charge Halo to $minPercent% '
        'or put it on the charger to update.';
  }

  /// Parses the [replBatteryCommand] reply, e.g. `"57.3,true"`.
  /// Returns null when the level is missing or negative (no battery API).
  static HaloBatteryReport? parseReplReply(String raw) {
    final parts = raw.trim().split(',');
    if (parts.length != 2) {
      return null;
    }
    final level = double.tryParse(parts[0].trim());
    if (level == null || level < 0) {
      return null;
    }
    final percent = level.floor();
    return HaloBatteryReport(
      // 0 = failed battery read on firmware, not an empty battery.
      percent: percent == 0 ? null : percent.clamp(1, 100),
      isCharging: parts[1].trim() == 'true',
    );
  }
}
