import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:logging/logging.dart';

class AndroidBtManager {
  static final _log = Logger('AndroidBtManager');

  Future<bool> ensurePermissions() async {
    // Caller orchestrates permission UI; here we can add platform checks if needed
    return true;
  }

  Future<void> enforceScanCooldown() async {}

  Stream<BrilliantScannedDevice> startScan() {
    // Delegate scanning to frame_ble wrapper for consistent device types
    try {
      return BrilliantBluetooth.scan()
      // Prevent unhandled stream errors from bubbling up and crashing debug sessions
      .handleError((e, st) {
        _log.fine('Scan stream error (ignored by manager): $e');
      });
    } catch (e) {
      // If scan throws synchronously, return a stream that completes immediately
      _log.fine('Scan start error (synchronous): $e');
      return const Stream<BrilliantScannedDevice>.empty();
    }
  }

  Future<void> stopScan() async {
    try {
      await FlutterBluePlus.stopScan();
    } catch (e) {
      _log.fine('stopScan error ignored: $e');
    }
  }

  /// Android Companion Device Manager (CDM) integration stubs
  ///
  /// These methods are placeholders for future Android 12+ CDM integration.
  /// Currently return safe defaults:
  /// - isCdmAssociated: false (assume not associated)
  /// - isBonded: false (assume not bonded)
  /// - resolveHybridPairing: true (assume resolved)
  /// - createBond: true (assume success)
  ///
  /// TODO: Implement proper CDM integration when Android 12+ becomes minimum target
  /// See: https://developer.android.com/guide/topics/connectivity/companion-device-pairing

  /// Check if device is associated via Android CDM
  Future<bool> isCdmAssociated(String macUpper) async => false;

  /// Check if device is bonded (system-level pairing)
  Future<bool> isBonded(String macUpper) async => false;

  /// Resolve hybrid CDM + classic bonding state
  Future<bool> resolveHybridPairing(String macUpper) async => true;

  /// Create Android bond (system pairing)
  Future<bool> createBond(String macUpper) async => true;

  Future<BrilliantDevice> connect(BrilliantScannedDevice scanned) async {
    // Delegate to frame_ble connect on the scanned device; services are enabled by library
    return BrilliantBluetooth.connect(scanned);
  }

  Future<void> disconnect(BrilliantDevice device) async {
    await device.disconnect();
  }

  Future<void> performGattCleanup({
    Duration delay = const Duration(seconds: 5),
  }) async {
    // Best-effort: ensure scan is stopped and give Android BLE stack time to settle
    try {
      await stopScan();
    } catch (_) {}
    await Future.delayed(delay);
  }

  /// Handle Android GATT errors (133/147) with cleanup
  Future<void> handleGattError(Object error) async {
    final errorStr = error.toString().toLowerCase();
    if (errorStr.contains('133') || errorStr.contains('147')) {
      _log.warning('Android GATT error detected, performing cleanup');
      await performGattCleanup();
    }
  }

  /// Android-specific reconnect backoff schedule
  ///
  /// Returns generator yielding delays: 3s, 12s, 25s
  /// Android requires longer delays than iOS because GATT stack needs
  /// time to clean up internal state after connection failures.
  ///
  /// First delay (3s) allows GATT cleanup after error 133/147
  /// Subsequent delays provide exponential backoff with GATT considerations
  ///
  /// See BluetoothConstants.androidReconnectDelays for source values.
  Iterable<Duration> reconnectBackoff() sync* {
    yield const Duration(seconds: 3);
    yield const Duration(seconds: 12);
    yield const Duration(seconds: 25);
  }
}
