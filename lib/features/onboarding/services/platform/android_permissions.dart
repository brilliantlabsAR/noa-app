import 'dart:async';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

/// Android-specific permission handling
///
/// Handles Android version differences, particularly for Bluetooth permissions
/// which changed significantly in Android 12 (API 31).
class AndroidPermissionHandler {
  static final _log = Logger('AndroidPermissionHandler');

  // Cache API level to avoid repeated platform channel calls
  int? _cachedApiLevel;

  /// Get Android API level
  ///
  /// Returns the Android SDK version (e.g., 31 for Android 12, 33 for Android 13).
  /// Caches the result for performance.
  Future<int> getAndroidApiLevel() async {
    if (_cachedApiLevel != null) {
      return _cachedApiLevel!;
    }

    try {
      final deviceInfo = DeviceInfoPlugin();
      final androidInfo = await deviceInfo.androidInfo;
      _cachedApiLevel = androidInfo.version.sdkInt;
      _log.fine('Android API level: $_cachedApiLevel');
      return _cachedApiLevel!;
    } catch (e, st) {
      _log.warning('Failed to get Android API level, defaulting to 24', e, st);
      // Default to minimum supported version if check fails
      _cachedApiLevel = 24;
      return _cachedApiLevel!;
    }
  }

  /// Check if Android 12+ (API 31+)
  ///
  /// Returns true if device is running Android 12 or higher,
  /// which requires bluetoothConnect and bluetoothScan permissions
  /// instead of legacy bluetooth and bluetoothAdmin.
  Future<bool> isAndroid12Plus() async {
    final apiLevel = await getAndroidApiLevel();
    return apiLevel >= 31;
  }

  /// Request Bluetooth permissions (handles API level differences)
  ///
  /// On Android 12+ (API 31+):
  /// - Requests bluetoothConnect and bluetoothScan
  ///
  /// On Android 7-11 (API 24-30):
  /// - Requests bluetooth permission (bluetoothAdmin is auto-granted)
  ///
  /// Returns map of Permission to PermissionStatus for all requested permissions.
  Future<Map<Permission, PermissionStatus>>
  requestBluetoothPermissions() async {
    final isAndroid12 = await isAndroid12Plus();
    final results = <Permission, PermissionStatus>{};

    try {
      if (isAndroid12) {
        // Android 12+ requires separate Bluetooth permissions
        _log.fine('Requesting Android 12+ Bluetooth permissions');
        final statuses = await [
          Permission.bluetoothConnect,
          Permission.bluetoothScan,
        ].request();

        results.addAll(statuses);
      } else {
        // Android 7-11 uses legacy Bluetooth permission
        _log.fine('Requesting legacy Bluetooth permission');
        final status = await Permission.bluetooth.request();
        results[Permission.bluetooth] = status;
      }

      _log.fine('Bluetooth permissions requested: $results');
      return results;
    } catch (e, st) {
      _log.warning('Failed to request Bluetooth permissions', e, st);
      rethrow;
    }
  }

  /// Check if location permission needed for Bluetooth scanning
  ///
  /// On Android, location permission is ALWAYS required for Bluetooth scanning,
  /// even with the neverForLocation manifest flag. This is an Android system
  /// requirement, not a Flutter limitation.
  ///
  /// Returns true (always required on Android).
  bool isLocationRequiredForBluetooth() => true;

  /// Get required permissions for current Android version
  ///
  /// Returns platform-specific permission list based on Android API level:
  /// - Android 12+ (API 31+): bluetoothConnect, locationWhenInUse, notification, mic
  /// - Android 7-11 (API 24-30): bluetooth, location, notification, mic
  Future<List<Permission>> getRequiredPermissions() async {
    final isAndroid12 = await isAndroid12Plus();

    if (isAndroid12) {
      // Android 12+ permissions
      // Note: bluetoothConnect represents all Bluetooth permissions for UI
      // Both bluetoothConnect and bluetoothScan are requested together when granted
      return [
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
        Permission.notification,
        Permission.microphone,
      ];
    } else {
      // Android 7-11 permissions
      return [
        Permission.bluetooth,
        Permission.location,
        Permission.notification,
        Permission.microphone,
      ];
    }
  }

  /// Check if Bluetooth permissions are granted
  ///
  /// Checks the appropriate permissions based on Android version.
  /// On Android 12+, both bluetoothConnect AND bluetoothScan must be granted.
  /// On Android 7-11, only bluetooth permission is checked.
  Future<bool> hasBluetoothPermissions() async {
    final isAndroid12 = await isAndroid12Plus();

    try {
      if (isAndroid12) {
        final connectStatus = await Permission.bluetoothConnect.status;
        final scanStatus = await Permission.bluetoothScan.status;
        return connectStatus.isGranted && scanStatus.isGranted;
      } else {
        final status = await Permission.bluetooth.status;
        return status.isGranted;
      }
    } catch (e, st) {
      _log.warning('Failed to check Bluetooth permissions', e, st);
      return false;
    }
  }
}
