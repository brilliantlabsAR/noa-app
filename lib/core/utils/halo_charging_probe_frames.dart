import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/utils/halo_battery_status_parser.dart';

/// Pure helpers for Halo frames seen while post-connection setup probes.
///
/// In the `main.lua` charging hold, Halo stays in `frame.standby` and older
/// scripts never answer the `0x22 → 0x16` probe. Every BLE wake still sends a
/// heartbeat keepalive `[0x01, 0xFE, 0x00]`, and timeouts send a battery frame
/// `[0x01, 0x0C, level, charging]`. Those mean Lua is running (charging idle),
/// so setup must not break into the REPL.
abstract final class HaloChargingProbeFrames {
  HaloChargingProbeFrames._();

  /// True for a REPL/print notification (anything not a `0x01` binary frame).
  static bool isTextFrame(List<int> raw) {
    return raw.isNotEmpty && raw[0] != DeviceDataFlags.luaOutput;
  }

  /// `dataResponse` payload (leading `0x01` stripped) is a heartbeat keepalive.
  static bool isHoldHeartbeat(List<int> data) {
    if (data.isEmpty || data[0] != DeviceDataFlags.keepalive) {
      return false;
    }
    final source = data.length > 1 ? data[1] : StandbyKeepaliveSource.timeout;
    return StandbyKeepaliveSource.isHeartbeatOnly(source);
  }

  /// Setup failed on the PATH A REPL firmware print (e.g. a binary keepalive
  /// decoded as the reply). Safe to retry while the BLE link stays up.
  static bool isReplFirmwareCheckFailure(Object error) {
    if (error is FormatException) {
      return true;
    }
    final message = error.toString();
    return message.contains('REPL firmware check failed') ||
        message.contains('FormatException');
  }
}

/// Collects charging-hold hints from `dataResponse` payloads during probing.
class HaloChargingProbeObserver {
  bool _sawHoldHeartbeat = false;
  HaloBatteryReport? _lastBattery;

  bool get sawHoldHeartbeat => _sawHoldHeartbeat;

  HaloBatteryReport? get lastBattery => _lastBattery;

  /// Heartbeat keepalive or a battery frame with charging=1 was seen.
  bool get indicatesChargingHold {
    return _sawHoldHeartbeat || (_lastBattery?.isCharging ?? false);
  }

  void add(List<int> data) {
    if (HaloChargingProbeFrames.isHoldHeartbeat(data)) {
      _sawHoldHeartbeat = true;
      return;
    }
    final report = HaloBatteryStatusParser.parse(data);
    if (report != null) {
      _lastBattery = report;
    }
  }
}
