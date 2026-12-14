import 'dart:async';
import 'dart:io';

import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:logging/logging.dart';

final _log = Logger("BluetoothScanningService");

/// DFU (Device Firmware Update) scanning utilities
///
/// This service provides DFU-specific scanning functionality for firmware updates.
/// It handles:
/// - Detecting DFU devices during firmware updates
/// - MAC address validation for Android DFU transitions
/// - Frame device detection during DFU mode
///
/// Note: General scanning is handled by BluetoothScanner in the new system.
class BluetoothScanningService {
  /// Start scanning specifically for DFU devices during firmware update
  static Future<bool> startDfuDeviceScan({
    required Function(BrilliantScannedDevice device) onDfuDeviceFound,
    String? originalDeviceId,
  }) async {
    _log.info("Starting DFU device scan");

    try {
      const scanTimeout = Duration(seconds: 15);
      final completer = Completer<bool>();
      Timer? timeoutTimer;
      StreamSubscription<BrilliantScannedDevice>? scanSub;

      timeoutTimer = Timer(scanTimeout, () {
        scanSub?.cancel();
        if (!completer.isCompleted) {
          _log.info("DFU scan timeout - no DFU devices found");
          completer.complete(false);
        }
      });

      scanSub = BrilliantBluetooth.scan().listen(
        (scannedDevice) async {
          _log.info(
            "Found advertising device: name='${scannedDevice.device.advName}', id='${scannedDevice.device.remoteId}'",
          );

          // Check if this is a DFU device
          if (isDfuDevice(scannedDevice, originalDeviceId)) {
            _log.info("DFU device found during firmware update");

            scanSub?.cancel();
            timeoutTimer?.cancel();

            onDfuDeviceFound(scannedDevice);
            if (!completer.isCompleted) {
              completer.complete(true);
            }
            return;
          }
        },
        onError: (error) {
          _log.warning("Error during DFU scan: $error");
          scanSub?.cancel();
          timeoutTimer?.cancel();
          if (!completer.isCompleted) {
            completer.complete(false);
          }
        },
      );

      final result = await completer.future;

      // Cleanup
      try {
        await BrilliantBluetooth.stopScan();
      } catch (e) {
        _log.fine("Error stopping DFU scan: $e");
      }

      return result;
    } catch (e) {
      _log.warning("Error in DFU scan: $e");
      try {
        await BrilliantBluetooth.stopScan();
      } catch (e) {
        _log.fine("Error stopping scan after error: $e");
      }
      return false;
    }
  }

  /// Check if a scanned device is a DFU device
  static bool isDfuDevice(
    BrilliantScannedDevice device,
    String? originalDeviceId,
  ) {
    // Check device name for "Frame Update" or "Halo Update" pattern
    final deviceName = device.device.advName.toLowerCase();
    if (deviceName.contains("frame update") ||
        deviceName.contains("halo update")) {
      return true;
    }

    // On Android, check if MAC address is one higher than original
    if (Platform.isAndroid && originalDeviceId != null) {
      return isNextMacAddress(device.device.remoteId.str, originalDeviceId);
    }
    return false;
  }

  /// Check if a device ID represents a MAC address that's one higher than the original
  static bool isNextMacAddress(String deviceId, String originalId) {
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
}
