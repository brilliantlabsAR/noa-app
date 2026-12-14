import 'dart:async';

import 'package:brilliant_ble/brilliant_bluetooth.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:brilliant_ble/brilliant_scanned_device.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';

final _log = Logger("BluetoothReconnector");

/// Simple auto-reconnect service for Bluetooth devices
/// Handles automatic reconnection to known devices with retry logic
class BluetoothReconnector {
  /// Maximum auto-reconnect attempts before giving up
  static const int maxAutoReconnectAttempts =
      BluetoothConstants.maxReconnectAttempts;

  /// Duration for quick device scan during reconnect
  static const Duration quickScanDuration = Duration(seconds: 2);

  /// Total timeout for auto-reconnect process
  static const Duration totalAutoReconnectTimeout =
      BluetoothConstants.autoReconnectTotalTimeout;

  Timer? _autoReconnectTimer;
  int _reconnectAttempts = 0;
  bool _isAutoReconnecting = false;

  /// Callback to check if system-connected device is available
  final Future<bool> Function(String deviceId) onCheckSystemDevice;

  /// Callback to scan for device
  final Future<BrilliantScannedDevice?> Function(String deviceId)
  onScanForDevice;

  /// Callback to connect to device
  final Future<bool> Function(BrilliantScannedDevice device) onConnect;

  /// Callback when reconnect state changes
  final void Function(bool isReconnecting, int attempts)
  onReconnectStateChanged;

  /// Callback when reconnect completes (success or failure)
  final void Function(bool success, String? errorMessage) onReconnectComplete;

  BluetoothReconnector({
    required this.onCheckSystemDevice,
    required this.onScanForDevice,
    required this.onConnect,
    required this.onReconnectStateChanged,
    required this.onReconnectComplete,
  });

  /// Get current reconnect state
  bool get isAutoReconnecting => _isAutoReconnecting;

  /// Get current reconnect attempt count
  int get reconnectAttempts => _reconnectAttempts;

  /// Attempt auto-reconnect to paired device
  /// Returns true if reconnect was started, false if conditions not met
  Future<bool> attemptReconnect({
    required String pairedDeviceId,
    required bool autoReconnectEnabled,
    required bool userInitiatedDisconnect,
    bool Function()? shouldContinue,
  }) async {
    // Validate reconnect conditions
    if (!autoReconnectEnabled) {
      _log.info("Auto-reconnect disabled, skipping reconnection attempt");
      return false;
    }

    if (userInitiatedDisconnect) {
      _log.info("User initiated disconnect, skipping auto-reconnect");
      return false;
    }

    if (shouldContinue != null && !shouldContinue()) {
      _log.info("Reconnect cancelled by shouldContinue gate");
      return false;
    }

    if (pairedDeviceId.isEmpty) {
      _log.info("No paired device, skipping auto-reconnect");
      return false;
    }

    // Check if already reconnecting
    if (_isAutoReconnecting) {
      _log.fine("Auto-reconnect already in progress");
      return false;
    }

    // Start reconnect process
    _reconnectAttempts++;
    _isAutoReconnecting = true;

    _log.info(
      "Starting auto-reconnect attempt $_reconnectAttempts of $maxAutoReconnectAttempts",
    );

    // Notify state change
    onReconnectStateChanged(_isAutoReconnecting, _reconnectAttempts);

    try {
      if (shouldContinue != null && !shouldContinue()) {
        _log.info("Reconnect aborted before system check");
        _resetReconnectState();
        return false;
      }

      // Fast path: Check for system-connected device first (no scanning needed)
      _log.info("Checking for system-connected device: $pairedDeviceId");
      final foundSystemDevice = await onCheckSystemDevice(pairedDeviceId);

      if (shouldContinue != null && !shouldContinue()) {
        _log.info("Reconnect aborted after system check");
        _resetReconnectState();
        return false;
      }

      if (foundSystemDevice) {
        _log.info("Auto-reconnect successful via system-connected device");
        _resetReconnectState();
        onReconnectComplete(true, null);
        return true;
      }

      // Slow path: Quick scan for device
      _log.info("System device not found, attempting quick scan");
      final device = await onScanForDevice(pairedDeviceId);

      if (shouldContinue != null && !shouldContinue()) {
        _log.info("Reconnect aborted after scan");
        _resetReconnectState();
        return false;
      }

      if (device != null) {
        _log.info(
          "Found device during auto-reconnect scan, attempting connection",
        );
        final success = await onConnect(device);

        if (success) {
          _log.info("Auto-reconnect successful via scan and connect");
          _resetReconnectState();
          onReconnectComplete(true, null);
          return true;
        } else {
          _log.warning("Auto-reconnect connection failed");
        }
      } else {
        _log.warning("Device not found during auto-reconnect scan");
      }

      // Connection failed - check if we should retry
      if (_reconnectAttempts < maxAutoReconnectAttempts) {
        // Calculate backoff delay (10s, 20s, 30s)
        final backoffSeconds = _reconnectAttempts * 10;
        _log.info(
          "Auto-reconnect attempt $_reconnectAttempts failed, retrying in ${backoffSeconds}s",
        );

        // Schedule retry with backoff
        _autoReconnectTimer?.cancel();
        _autoReconnectTimer = Timer(Duration(seconds: backoffSeconds), () {
          if (shouldContinue != null && !shouldContinue()) {
            _log.info("Reconnect retry cancelled by shouldContinue gate");
            _resetReconnectState();
            return;
          }
          // Retry with same parameters
          attemptReconnect(
            pairedDeviceId: pairedDeviceId,
            autoReconnectEnabled: autoReconnectEnabled,
            userInitiatedDisconnect: userInitiatedDisconnect,
            shouldContinue: shouldContinue,
          );
        });

        return true; // Still trying
      } else {
        _log.warning(
          "Auto-reconnect failed after $maxAutoReconnectAttempts attempts",
        );
        _isAutoReconnecting = false;
        onReconnectStateChanged(_isAutoReconnecting, _reconnectAttempts);
        onReconnectComplete(
          false,
          "Auto-reconnect failed after $maxAutoReconnectAttempts attempts",
        );
        return false;
      }
    } catch (error) {
      _log.severe("Error during auto-reconnect: $error");
      _isAutoReconnecting = false;
      onReconnectStateChanged(_isAutoReconnecting, _reconnectAttempts);
      onReconnectComplete(false, "Auto-reconnect error: $error");
      return false;
    }
  }

  /// Reconnect to known device using BrilliantBluetooth.reconnect()
  /// This is the simplified reconnect path for iOS restoration
  Future<BrilliantDevice?> reconnectToKnownDevice(String uuid) async {
    try {
      _log.info("Attempting direct reconnection to device: $uuid");

      // Use Flutter Blue Plus reconnect with the UUID
      final device = await BrilliantBluetooth.reconnect(uuid);

      _log.info("Direct reconnection successful");
      return device;
    } catch (e) {
      _log.warning("Direct reconnection failed - $e");
      return null;
    }
  }

  /// Cancel auto-reconnect in progress
  void cancel() {
    if (_autoReconnectTimer != null) {
      _log.info("Cancelling auto-reconnect timer");
      _autoReconnectTimer?.cancel();
      _autoReconnectTimer = null;
    }

    if (_isAutoReconnecting) {
      _log.info("Stopping auto-reconnect process");
      _isAutoReconnecting = false;
      onReconnectStateChanged(_isAutoReconnecting, _reconnectAttempts);
    }
  }

  /// Alias for cancel() for backwards compatibility
  void cancelAutoReconnect() => cancel();

  /// Reset reconnect state after successful connection
  void _resetReconnectState() {
    _reconnectAttempts = 0;
    _isAutoReconnecting = false;
    onReconnectStateChanged(_isAutoReconnecting, _reconnectAttempts);
  }

  /// Reset reconnect attempts (public method for manual reset)
  void resetReconnectAttempts() {
    _log.info("Resetting reconnect attempts counter");
    _reconnectAttempts = 0;
  }

  /// Dispose and cleanup
  void dispose() {
    _log.fine("Disposing BluetoothReconnector");
    cancelAutoReconnect();
  }
}
