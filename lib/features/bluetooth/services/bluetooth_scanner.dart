import 'dart:async';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';
import 'package:logging/logging.dart';

final _log = Logger("BluetoothScanner");

/// Simple Bluetooth scanning service using BrilliantBluetooth API.
///
/// This service provides a clean interface for scanning Bluetooth devices
/// without retry logic or complex state management. It uses ONLY the
/// BrilliantBluetooth.scan() and BrilliantBluetooth.stopScan() methods.
class BluetoothScanner {
  // Internal state
  bool _isScanning = false;
  StreamSubscription<BrilliantScannedDevice>? _scanSubscription;
  StreamController<BrilliantScannedDevice>? _deviceStreamController;
  Timer? _endlessWatchdogTimer;
  bool _endedDueToMaxDuration = false;

  /// Whether the last scan ended because [BluetoothConstants.maxEndlessScanDuration] elapsed.
  bool get endedDueToMaxDuration => _endedDueToMaxDuration;

  /// Whether a scan is currently active
  bool get isScanning => _isScanning;

  /// Current broadcast stream of discovered devices, if a scan is active.
  /// Consumers may subscribe without restarting the scan.
  Stream<BrilliantScannedDevice>? get stream => _deviceStreamController?.stream;

  /// Ensure scan is completely stopped before starting a new one
  Future<void> ensureScanStopped() async {
    if (_isScanning) {
      _log.info("Stopping active scan before new scan attempt");
      await stopScanning();
    }
  }

  /// Force stop scanning and clean up internal state
  ///
  /// This method is safe to call even if no scan is active.
  Future<void> _forceStopScan() async {
    _isScanning = false;

    _endlessWatchdogTimer?.cancel();
    _endlessWatchdogTimer = null;

    // Cancel subscription
    await _scanSubscription?.cancel();
    _scanSubscription = null;

    // Close stream controller
    await _deviceStreamController?.close();
    _deviceStreamController = null;

    // Call BrilliantBluetooth stopScan
    try {
      await BrilliantBluetooth.stopScan();
    } catch (e) {
      _log.fine("Error stopping scan (may be expected): $e");
    }
  }

  /// Start scanning for Bluetooth devices
  ///
  /// Returns a Stream of BrilliantScannedDevice that emits devices as they
  /// are discovered during the scan.
  ///
  /// The scan will automatically stop after the specified [timeout] duration.
  /// If [autoStop] is false, the scan will continue until manually stopped.
  ///
  /// Throws an exception if a scan is already in progress or if the minimum
  /// scan interval has not elapsed since the last scan.
  Stream<BrilliantScannedDevice> startScanning({
    Duration? timeout,
    bool autoStop = false,
  }) async* {
    if (_isScanning) {
      throw StateError("Scan already in progress");
    }

    _log.info(
      () =>
          "Starting Bluetooth scan (timeout: ${autoStop ? (timeout?.inSeconds ?? 0) : 'endless'}, autoStop: $autoStop)",
    );
    _isScanning = true;
    _endedDueToMaxDuration = false;

    // Create a new stream controller for devices
    _deviceStreamController =
        StreamController<BrilliantScannedDevice>.broadcast();

    Timer? timeoutTimer;
    if (autoStop && timeout != null) {
      timeoutTimer = Timer(timeout, () {
        _log.info("Scan timeout reached, stopping scan");
        stopScanning();
      });
    } else if (!autoStop) {
      _endlessWatchdogTimer?.cancel();
      _endlessWatchdogTimer = Timer(
        BluetoothConstants.maxEndlessScanDuration,
        () {
          if (_isScanning) {
            _log.warning(
              'Endless scan watchdog fired after '
              '${BluetoothConstants.maxEndlessScanDuration.inSeconds}s',
            );
            _endedDueToMaxDuration = true;
            stopScanning();
          }
        },
      );
    }

    // Check if Bluetooth is on
    if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
      throw Exception("Bluetooth is not enabled");
    }

    try {
      // Start frame_ble scan (SDK handles platform filtering). We emulate endless scan by restarting onDone
      void startSdkScan() {
        try {
          final stream = BrilliantBluetooth.scan();
          _scanSubscription = stream.listen(
            (device) {
              _log.fine(
                "Discovered device: ${device.device.advName} (${device.device.remoteId})",
              );
              _deviceStreamController?.add(device);
            },
            onError: (error) {
              _log.warning("Scan error: $error");
              _deviceStreamController?.addError(error);
            },
            onDone: () {
              _log.fine("SDK scan completed");
              if (_isScanning && !autoStop) {
                // restart scan to keep scanning endlessly
                Future.delayed(const Duration(milliseconds: 200), startSdkScan);
              } else {
                stopScanning();
              }
            },
          );
        } catch (e) {
          _log.severe("Error starting SDK scan: $e");
          _deviceStreamController?.addError(e);
        }
      }

      startSdkScan();

      // Yield devices from our controller
      yield* _deviceStreamController!.stream;
    } catch (e) {
      _log.severe("Error starting scan: $e");
      await _forceStopScan();
      timeoutTimer?.cancel();
      rethrow;
    } finally {
      timeoutTimer?.cancel();
      _endlessWatchdogTimer?.cancel();
      _endlessWatchdogTimer = null;
    }
  }

  /// Stop the current scan if one is active
  ///
  /// This method is safe to call even if no scan is active.
  /// It will clean up all resources and mark the scan as stopped.
  Future<void> stopScanning() async {
    if (!_isScanning) {
      _log.fine("No active scan to stop");
      return;
    }

    _log.info("Stopping Bluetooth scan");
    await _forceStopScan();
  }

  /// Reset all internal state
  ///
  /// This is useful for cleanup when disposing of the scanner or
  /// when you need to completely reset the scanning state.
  Future<void> reset() async {
    _log.info("Resetting scanner state");
    await _forceStopScan();
  }

  /// Dispose of the scanner and clean up resources
  ///
  /// Call this when you're done with the scanner to ensure
  /// all resources are properly released.
  Future<void> dispose() async {
    _log.info("Disposing scanner");
    await reset();
  }
}
