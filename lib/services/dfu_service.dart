import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';

part 'dfu_service.freezed.dart';

final _log = Logger("DfuService");

/// DFU (Device Firmware Update) state management
@freezed
sealed class DfuState with _$DfuState {
  const factory DfuState({
    @Default(false) bool isDfuTransition,
    @Default(null) String? originalDeviceId,
    @Default(null) String? originalDeviceName,
    @Default(null) BrilliantDeviceType? originalDeviceType,
    @Default(null) String? originalFirmwareVersion,
    @Default(null) String? dfuDeviceId,
    @Default(false) bool scanningForDfu,
    @Default(0.0) double firmwareUpdateProgress,
    @Default(null) String? currentFirmwarePhase,
  }) = _DfuState;
}

/// DFU service for managing firmware update operations
class DfuService {
  static DfuState _currentState = const DfuState();
  static final StreamController<DfuState> _stateController =
      StreamController<DfuState>.broadcast();

  /// Stream of DFU state changes
  static Stream<DfuState> get stateStream => _stateController.stream;

  /// Current DFU state
  static DfuState get currentState => _currentState;

  /// Update DFU state
  static void updateState(DfuState Function(DfuState) updater) {
    final newState = updater(_currentState);
    if (newState != _currentState) {
      _currentState = newState;
      _stateController.add(_currentState);
    }
  }

  /// Clear DFU state
  static void clearState() {
    updateState((_) => const DfuState());
  }

  /// Update firmware update progress with detailed tracking
  static void updateFirmwareProgress(double progress, {String? phase}) {
    _log.info(
      "Firmware update progress: ${(progress * 100).toInt()}%${phase != null ? ' ($phase)' : ''}",
    );

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: progress,
        currentFirmwarePhase: phase,
      ),
    );
  }

  /// Transition to firmware update state
  static void transitionToFirmwareUpdate({
    required String? currentDeviceId,
    required String? currentDeviceName,
    required BrilliantDeviceType? currentDeviceType,
    String? currentFirmwareVersion,
  }) {
    _log.info("Transitioning to firmware update state for $currentDeviceType");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 0.0,
        currentFirmwarePhase: "Initializing firmware update",
        isDfuTransition: true,
        originalDeviceId: currentDeviceId,
        originalDeviceName: currentDeviceName,
        originalDeviceType: currentDeviceType,
        originalFirmwareVersion: currentFirmwareVersion,
      ),
    );
  }

  /// Start scanning for DFU device after normal device enters DFU mode
  static void startDfuScan() {
    _log.info("Starting scan for DFU device");

    updateState(
      (current) => current.copyWith(
        scanningForDfu: true,
        currentFirmwarePhase: "Scanning for DFU device...",
        firmwareUpdateProgress: 0.3,
      ),
    );
  }

  /// Set DFU device found
  static void setDfuDevice(String dfuDeviceId) {
    _log.info("DFU device found: $dfuDeviceId");

    updateState(
      (current) => current.copyWith(
        scanningForDfu: false,
        dfuDeviceId: dfuDeviceId,
        currentFirmwarePhase: "Connecting to DFU device...",
        firmwareUpdateProgress: 0.4,
      ),
    );
  }

  /// True while Halo post-update flow is uploading Lua scripts to the device.
  static bool get isHaloPostUpdateScriptPhase {
    final phase = _currentState.currentFirmwarePhase;
    return isAwaitingHaloPostUpdateReconnect && phase == 'Uploading scripts...';
  }

  /// True while Halo mcumgr finished but the app is still waiting for BLE reconnect.
  static bool get isAwaitingHaloPostUpdateReconnect {
    final s = _currentState;
    if (!s.isDfuTransition ||
        s.originalDeviceType != BrilliantDeviceType.halo) {
      return false;
    }
    final phase = s.currentFirmwarePhase;
    if (phase == null || phase.isEmpty) {
      return false;
    }
    return phase == 'Restarting device...' ||
        phase == 'Waiting for reconnection...' ||
        phase == 'Reconnecting...';
  }

  /// Clear DFU transition state after completion
  static void clearDfuTransition() {
    _log.info("Clearing DFU transition state");

    updateState(
      (current) => current.copyWith(
        isDfuTransition: false,
        originalDeviceId: null,
        originalDeviceName: null,
        originalDeviceType: null,
        dfuDeviceId: null,
        scanningForDfu: false,
        currentFirmwarePhase: null,
        firmwareUpdateProgress: 0.0,
      ),
    );
  }

  /// Update to "Restarting device..." phase (Halo only)
  /// Called after mcumgr update completes successfully
  static void updateToRestartingPhase() {
    _log.info("Update complete - device restarting");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 1.0,
        currentFirmwarePhase: "Restarting device...",
      ),
    );
  }

  /// Update to "Waiting for reconnection..." phase (Halo only)
  /// Called after device disconnects post-update
  static void updateToWaitingForReconnectPhase() {
    _log.info("Waiting for device to reconnect");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 1.0,
        currentFirmwarePhase: "Waiting for reconnection...",
      ),
    );
  }

  /// Update to "Reconnecting..." phase (Halo only)
  /// Called when device is detected and reconnection starts
  static void updateToReconnectingPhase() {
    _log.info("Device detected - reconnecting");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 1.0,
        currentFirmwarePhase: "Reconnecting...",
      ),
    );
  }

  /// Update to "Uploading scripts..." phase (Halo only)
  /// Called during post-connection setup
  static void updateToUploadingScriptsPhase() {
    _log.info("Uploading Lua scripts");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 1.0,
        currentFirmwarePhase: "Uploading scripts...",
      ),
    );
  }

  /// Update to reconnection timeout error (Halo only)
  /// Called when device doesn't reconnect within timeout period
  static void updateToReconnectionTimeout() {
    _log.warning("Device reconnection timeout");

    updateState(
      (current) => current.copyWith(
        firmwareUpdateProgress: 0.0,
        currentFirmwarePhase:
            "Reconnection timeout - Please try reconnecting manually",
      ),
    );
  }

  /// Check if a scanned device is a DFU device
  static bool isDfuDevice(
    BrilliantScannedDevice device, {
    String? originalDeviceId,
  }) {
    // Check device name for "Frame Update" or "Halo Update" pattern
    final deviceName = device.device.advName.toLowerCase();
    if (deviceName.contains("frame update") ||
        deviceName.contains("halo update")) {
      return true;
    }

    // On Android, check if MAC address is one higher than original
    if (Platform.isAndroid && originalDeviceId != null) {
      return _isNextMacAddress(device.device.remoteId.str, originalDeviceId);
    }

    return false;
  }

  /// Check if a device ID represents a MAC address that's one higher than the original
  static bool _isNextMacAddress(String deviceId, String originalId) {
    // This is only relevant for Android MAC addresses
    if (!Platform.isAndroid) return false;

    // Check if both IDs look like MAC addresses (contain colons)
    if (!deviceId.contains(':') || !originalId.contains(':')) return false;

    try {
      // Extract the last byte of each MAC address
      final deviceParts = deviceId.split(':');
      final originalParts = originalId.split(':');

      if (deviceParts.length != 6 || originalParts.length != 6) return false;

      // Compare first 5 bytes - they should be identical
      for (int i = 0; i < 5; i++) {
        if (deviceParts[i].toUpperCase() != originalParts[i].toUpperCase()) {
          return false;
        }
      }

      // Check if the last byte is one higher
      final deviceLastByte = int.parse(deviceParts[5], radix: 16);
      final originalLastByte = int.parse(originalParts[5], radix: 16);

      return deviceLastByte == (originalLastByte + 1) % 256;
    } catch (e) {
      _log.warning("Error parsing MAC addresses for DFU check: $e");
      return false;
    }
  }

  /// Start scanning specifically for DFU devices during firmware update
  static Future<BrilliantScannedDevice?> scanForDfuDevice({
    required Future<bool> Function() fallbackScanForFrameDevices,
    required List<BrilliantScannedDevice> Function() getDiscoveredDevices,
  }) async {
    _log.info("Starting DFU device scan");

    try {
      // Use the fallback scan method which is designed for Frame devices
      final foundDevices = await fallbackScanForFrameDevices();

      if (foundDevices) {
        // Check if we found any DFU devices
        final dfuDevices = getDiscoveredDevices()
            .where(
              (device) => isDfuDevice(
                device,
                originalDeviceId: _currentState.originalDeviceId,
              ),
            )
            .toList();

        if (dfuDevices.isNotEmpty) {
          final dfuDevice = dfuDevices.first;
          _log.info(
            "Found DFU device: ${dfuDevice.device.advName} (${dfuDevice.device.remoteId})",
          );

          setDfuDevice(dfuDevice.device.remoteId.str);
          return dfuDevice;
        }
      }

      _log.warning("No DFU devices found during scan");

      updateState(
        (current) => current.copyWith(
          scanningForDfu: false,
          currentFirmwarePhase: "DFU device not found",
        ),
      );

      return null;
    } catch (e) {
      _log.severe("Error during DFU device scan: $e");

      updateState(
        (current) => current.copyWith(
          scanningForDfu: false,
          currentFirmwarePhase: "Scan failed",
        ),
      );

      rethrow;
    }
  }

  /// Dispose resources
  static void dispose() {
    _stateController.close();
  }
}
