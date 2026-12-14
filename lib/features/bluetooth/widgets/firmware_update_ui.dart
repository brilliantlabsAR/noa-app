import 'package:brilliant_ble/brilliant_device.dart';
import 'package:noa/core/constants/firmware_versions.dart';

/// Copy helpers for the dedicated firmware update screen.
abstract final class FirmwareUpdateUi {
  static const String uploadingStatus = 'Uploading firmware…';

  static bool isFailedPhase(String phase) {
    final lower = phase.toLowerCase();
    return lower.contains('failed') ||
        lower.contains('error') ||
        lower.contains('timeout');
  }

  static bool isCompletePhase(String phase) {
    final lower = phase.toLowerCase();
    return lower.contains('complete') || lower.contains('connection setup');
  }

  /// One phase line — never a generic extra "In progress".
  static String displayPhase(String? phase) {
    if (phase == null || phase.trim().isEmpty) {
      return uploadingStatus;
    }
    return statusFor(phase, failed: isFailedPhase(phase));
  }

  static String statusFor(String phase, {required bool failed}) {
    if (failed) {
      return phase;
    }
    final lower = phase.toLowerCase();
    if (lower == 'in progress' || lower == 'updating') {
      return uploadingStatus;
    }
    return phase;
  }

  static String targetVersion(BrilliantDeviceType? deviceType) {
    if (deviceType == BrilliantDeviceType.frame) {
      return DeviceFirmwareVersions.frameFirmwareVersion;
    }
    if (deviceType == BrilliantDeviceType.halo) {
      return DeviceFirmwareVersions.haloFirmwareVersion;
    }
    return 'Unknown';
  }
}
