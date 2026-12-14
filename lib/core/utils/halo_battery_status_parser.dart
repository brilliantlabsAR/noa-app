import 'package:noa/core/constants/device_constants.dart';

/// Parsed Halo `0x0C` battery report (percent plus optional charging flag).
class HaloBatteryReport {
  const HaloBatteryReport({required this.percent, required this.isCharging});

  /// Battery level 1–100. Null when Halo could not read its battery:
  /// firmware `frame.battery_level()` returns 0 on a failed read, and a
  /// running Halo is never really at 0%.
  final int? percent;

  /// True when Lua sent a non-zero charging byte. Absent on legacy 2-byte packets.
  final bool isCharging;
}

/// Pure parser for device → phone battery status packets.
abstract final class HaloBatteryStatusParser {
  HaloBatteryStatusParser._();

  /// Parses `[0x0C, percent]` or `[0x0C, percent, charging]`.
  ///
  /// Returns null when the flag is missing or the level byte is absent.
  static HaloBatteryReport? parse(List<int> data) {
    if (data.isEmpty || data[0] != DeviceDataFlags.batteryStatus) {
      return null;
    }
    if (data.length < 2) {
      return null;
    }
    final raw = data[1];
    final percent = raw == 0 ? null : raw.clamp(1, 100);
    final isCharging = data.length >= 3 && data[2] != 0;
    return HaloBatteryReport(percent: percent, isCharging: isCharging);
  }
}
