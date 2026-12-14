import 'package:noa/models/device_history.dart';
import 'package:noa/core/utils/user_prefs.dart';

/// Service for managing Bluetooth-related persistence using UserPrefs.
/// Handles device history, nicknames, auto-reconnect settings, and connection state.
///
/// This service provides a clean abstraction over UserPrefs for all Bluetooth
/// persistence needs, keeping the bluetooth_controller focused on connection logic.
class BluetoothPreferences {
  final UserPrefs _prefs;

  BluetoothPreferences(this._prefs);

  // ============ Paired Device Management ============

  /// Get the currently paired device ID
  Future<String?> getPairedDevice() async {
    return _prefs.getPairedDevice();
  }

  /// Save a device as the paired device
  Future<void> savePairedDevice(String deviceId) async {
    await _prefs.savePairedDevice(deviceId);
  }

  /// Remove the paired device
  Future<void> removePairedDevice() async {
    await _prefs.removePairedDevice();
  }

  // ============ Last Connected Device ============

  /// Get the last connected device ID
  Future<String?> getLastConnectedDevice() async {
    return _prefs.getLastConnectedDevice();
  }

  /// Save the last connected device
  Future<void> saveLastConnectedDevice(String deviceId) async {
    await _prefs.saveLastConnectedDevice(deviceId);
  }

  /// Clear the last connected device
  Future<void> clearLastConnectedDevice() async {
    await _prefs.clearLastConnectedDevice();
  }

  // ============ Device History Management ============

  /// Get the full device connection history
  Future<List<DeviceHistory>> getDeviceHistory() async {
    return _prefs.getDeviceHistory();
  }

  /// Save the device history list
  Future<void> saveDeviceHistory(List<DeviceHistory> devices) async {
    await _prefs.saveDeviceHistory(devices);
  }

  /// Add or update a device in the history
  /// Automatically maintains a maximum of 10 devices
  Future<void> addOrUpdateDevice(DeviceHistory device) async {
    await _prefs.addOrUpdateDevice(device);
  }

  /// Remove a device from the history by device ID
  Future<void> removeDeviceFromHistory(String deviceId) async {
    await _prefs.removeDevice(deviceId);
  }

  /// Clear all device history
  Future<void> clearDeviceHistory() async {
    await _prefs.clearDeviceHistory();
  }

  /// Find a device in history by device ID
  Future<DeviceHistory?> findDeviceInHistory(String deviceId) async {
    final history = await getDeviceHistory();
    try {
      return history.firstWhere((d) => d.id == deviceId);
    } catch (_) {
      return null;
    }
  }

  // ============ Device Nickname Management ============

  /// Get all device nicknames (map of MAC address to nickname)
  Future<Map<String, String>> getDeviceNicknames() async {
    return _prefs.getDeviceNicknames();
  }

  /// Save a nickname for a device
  Future<void> saveDeviceNickname(String macAddress, String nickname) async {
    await _prefs.saveDeviceNickname(macAddress, nickname);
  }

  /// Remove a device nickname
  Future<void> removeDeviceNickname(String macAddress) async {
    await _prefs.removeDeviceNickname(macAddress);
  }

  /// Clear all device nicknames
  Future<void> clearDeviceNicknames() async {
    await _prefs.clearDeviceNicknames();
  }

  /// Get nickname for a specific device
  Future<String?> getDeviceNickname(String macAddress) async {
    final nicknames = await getDeviceNicknames();
    return nicknames[macAddress];
  }

  // ============ Auto-Reconnect Settings ============

  /// Get the global auto-reconnect enabled state
  /// Returns true by default
  Future<bool> getGlobalAutoReconnectEnabled() async {
    return _prefs.getGlobalAutoReconnectEnabled();
  }

  /// Set the global auto-reconnect enabled state
  Future<void> setGlobalAutoReconnectEnabled(bool enabled) async {
    await _prefs.setGlobalAutoReconnectEnabled(enabled);
  }

  // ============ Device Disconnect State ============

  /// Save whether a disconnect was user-initiated
  /// Used to determine whether to auto-reconnect
  Future<void> saveDeviceDisconnectState(
    String deviceId,
    bool wasUserInitiated,
  ) async {
    await _prefs.saveDeviceDisconnectState(deviceId, wasUserInitiated);
  }

  /// Get whether a device disconnect was user-initiated
  /// Returns null if no state is saved for this device
  Future<bool?> getDeviceDisconnectState(String deviceId) async {
    return _prefs.getDeviceDisconnectState(deviceId);
  }

  /// Clear the disconnect state for a device
  Future<void> clearDeviceDisconnectState(String deviceId) async {
    await _prefs.clearDeviceDisconnectState(deviceId);
  }

  // ============ Batch Operations ============

  /// Save a device as paired and update its history entry
  /// This is a convenience method for the common pairing flow
  Future<void> saveNewPairedDevice({
    required String deviceId,
    required String deviceName,
    required String macAddress,
    String? firmwareVersion,
    String? nickname,
  }) async {
    // Save as paired device
    await savePairedDevice(deviceId);

    // Save as last connected
    await saveLastConnectedDevice(deviceId);

    // Add to device history
    await addOrUpdateDevice(
      DeviceHistory(
        id: deviceId,
        name: deviceName,
        macAddress: macAddress,
        lastConnected: DateTime.now(),
        firmwareVersion: firmwareVersion,
        nickname: nickname,
      ),
    );

    // Clear any previous disconnect state
    await clearDeviceDisconnectState(deviceId);

    // Enable auto-reconnect by default for newly paired devices
    await setGlobalAutoReconnectEnabled(true);
  }

  /// Clear all data for a specific device
  /// Used when forgetting/unpairing a device
  Future<void> clearDeviceData(String deviceId) async {
    // Remove from paired device if it matches
    final pairedDevice = await getPairedDevice();
    if (pairedDevice == deviceId) {
      await removePairedDevice();
    }

    // Clear last connected if it matches
    final lastConnected = await getLastConnectedDevice();
    if (lastConnected == deviceId) {
      await clearLastConnectedDevice();
    }

    // Clear disconnect state
    await clearDeviceDisconnectState(deviceId);

    // Note: We intentionally don't remove from device history
    // to preserve the user's connection history
  }

  /// Completely reset all Bluetooth preferences
  /// Used for troubleshooting or account logout
  Future<void> resetAllBluetoothPreferences() async {
    await removePairedDevice();
    await clearLastConnectedDevice();
    await clearDeviceHistory();
    await clearDeviceNicknames();
    await setGlobalAutoReconnectEnabled(true); // Reset to default

    // Clear all device disconnect states
    // Note: This requires clearing all keys with the prefix,
    // which is handled by UserPrefs.clear()
  }

  // ============ Validation Helpers ============

  /// Check if a device should auto-reconnect
  /// Returns false if the device was user-disconnected or auto-reconnect is disabled
  Future<bool> shouldAutoReconnect(String deviceId) async {
    // Check global setting
    final globalEnabled = await getGlobalAutoReconnectEnabled();
    if (!globalEnabled) return false;

    // Check if device was user-disconnected
    final wasUserDisconnected = await getDeviceDisconnectState(deviceId);
    if (wasUserDisconnected == true) return false;

    return true;
  }

  /// Get display name for a device (nickname if available, otherwise device name)
  Future<String> getDeviceDisplayName(String deviceId) async {
    final device = await findDeviceInHistory(deviceId);
    if (device == null) return deviceId;

    if (device.nickname != null && device.nickname!.isNotEmpty) {
      return device.nickname!;
    }

    return device.name;
  }
}
