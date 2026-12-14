import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:noa/core/constants/bluetooth_constants.dart';

import '../models/permission_result.dart';
import 'platform/android_permissions.dart';
import 'platform/ios_permissions.dart';

/// Exception thrown when permission checking fails
class PermissionCheckException implements Exception {
  final String message;
  final Permission? permission;
  final Object? originalError;
  final StackTrace? stackTrace;

  PermissionCheckException(
    this.message, {
    this.permission,
    this.originalError,
    this.stackTrace,
  });

  @override
  String toString() {
    final buffer = StringBuffer('PermissionCheckException: $message');
    if (permission != null) {
      buffer.write(' (Permission: ${permission!.toString()})');
    }
    if (originalError != null) {
      buffer.write(' | Original error: $originalError');
    }
    return buffer.toString();
  }
}

/// Service for checking permission and system service status
///
/// Handles platform-specific differences between iOS and Android,
/// including Android 12+ Bluetooth permission requirements and
/// iOS location permission limited status.
class PermissionChecker {
  final Logger _log = Logger('PermissionChecker');
  final IOSPermissionHandler _iosHandler = IOSPermissionHandler();

  /// Check all required permissions and return results
  ///
  /// This method checks permission status AND system service status
  /// (e.g., Bluetooth enabled, Location services enabled) for all
  /// required permissions.
  ///
  /// Returns a map of Permission to PermissionResult.
  /// Throws PermissionCheckException if unable to check permissions.
  Future<Map<Permission, PermissionResult>> checkAllPermissions() async {
    try {
      final requiredPermissions = getRequiredPermissions();
      _log.fine('Checking ${requiredPermissions.length} required permissions');

      // Check permissions concurrently for performance
      final results = await Future.wait(
        requiredPermissions.map((permission) => checkPermission(permission)),
      );

      // Build map of Permission -> PermissionResult
      final resultMap = <Permission, PermissionResult>{};
      for (var i = 0; i < requiredPermissions.length; i++) {
        resultMap[requiredPermissions[i]] = results[i];
      }

      _log.fine('All permissions checked: ${resultMap.length} results');
      return resultMap;
    } catch (e, st) {
      _log.severe('Failed to check all permissions', e, st);
      throw PermissionCheckException(
        'Failed to check all permissions',
        originalError: e,
        stackTrace: st,
      );
    }
  }

  /// Check a specific permission and its associated system service
  ///
  /// [permission] - The permission to check
  ///
  /// Returns a PermissionResult containing both permission status
  /// and system service status.
  /// Throws PermissionCheckException if unable to check permission.
  Future<PermissionResult> checkPermission(Permission permission) async {
    try {
      _log.fine('Checking permission: $permission');

      // Use Geolocator for location permissions (more reliable on iOS)
      if (_isLocationPermission(permission)) {
        final locationStatus = await Geolocator.checkPermission();
        final status = _convertLocationPermissionStatus(locationStatus);
        _log.fine(
          'Location permission via Geolocator: $locationStatus -> $status',
        );

        final canRequest = locationStatus != LocationPermission.deniedForever;
        final serviceEnabled = await _checkSystemServiceForPermission(
          permission,
        );

        return PermissionResult(
          permission: permission,
          status: status,
          serviceEnabled: serviceEnabled,
          canRequest: canRequest,
          // When In Use is required; a leftover Always grant is not.
          isRequired: permission != Permission.locationAlways,
        );
      }

      // iOS: Use native method for Bluetooth permission check
      // permission_handler doesn't work correctly for Bluetooth on iOS
      if (Platform.isIOS && _isBluetoothPermission(permission)) {
        const channel = MethodChannel(BluetoothConstants.frameBluetoothChannel);
        try {
          final String nativeStatus = await channel.invokeMethod(
            'checkBluetoothPermission',
          );
          final status = _convertNativeBluetoothStatus(nativeStatus);
          _log.fine(
            'iOS Bluetooth permission via native: $nativeStatus -> $status',
          );

          final canRequest = status != PermissionStatus.permanentlyDenied;
          final serviceEnabled = await _checkSystemServiceForPermission(
            permission,
          );

          return PermissionResult(
            permission: permission,
            status: status,
            serviceEnabled: serviceEnabled,
            canRequest: canRequest,
            isRequired: true,
          );
        } catch (e) {
          _log.warning('Failed to check iOS Bluetooth via native: $e');
          // Fall through to default handling
        }
      }

      // Android 12+ Bluetooth: Check BOTH bluetoothConnect and bluetoothScan
      if (Platform.isAndroid && permission == Permission.bluetoothConnect) {
        final connectStatus = await Permission.bluetoothConnect.status;
        final scanStatus = await Permission.bluetoothScan.status;

        // Both must be granted for Bluetooth to be considered granted.
        // Android `status` never reports permanentlyDenied (only `request()`
        // can), so a not-granted pair is always requestable here.
        final combinedGranted = connectStatus.isGranted && scanStatus.isGranted;
        final status = combinedGranted
            ? PermissionStatus.granted
            : PermissionStatus.denied;

        _log.fine(
          'Android Bluetooth combined status: connect=$connectStatus, scan=$scanStatus -> $status',
        );

        const canRequest = true;
        final serviceEnabled = await _checkSystemServiceForPermission(
          permission,
        );

        return PermissionResult(
          permission: permission,
          status: status,
          serviceEnabled: serviceEnabled,
          canRequest: canRequest,
          isRequired: true,
        );
      }

      // Get permission status (Android and fallback)
      final status = await permission.status;
      _log.fine('Permission $permission status: $status');

      // Determine if permission can be requested
      final canRequest = await canRequestPermission(permission);

      // Check system service status based on permission type
      final serviceEnabled = await _checkSystemServiceForPermission(permission);

      return PermissionResult(
        permission: permission,
        status: status,
        serviceEnabled: serviceEnabled,
        canRequest: canRequest,
        isRequired: true,
      );
    } catch (e, st) {
      _log.warning('Failed to check permission: $permission', e, st);
      throw PermissionCheckException(
        'Failed to check permission',
        permission: permission,
        originalError: e,
        stackTrace: st,
      );
    }
  }

  /// Check system service status for a specific permission
  ///
  /// Maps permissions to their associated system services:
  /// - Bluetooth permissions → Bluetooth service
  /// - Location permissions → Location service
  /// - Other permissions → always enabled
  Future<bool> _checkSystemServiceForPermission(Permission permission) async {
    // Check if permission requires Bluetooth service
    if (_isBluetoothPermission(permission)) {
      return await isBluetoothServiceEnabled();
    }

    // Check if permission requires Location service
    if (_isLocationPermission(permission)) {
      return await isLocationServiceEnabled();
    }

    // Other permissions (notifications, etc.) don't have system service requirements
    return true;
  }

  /// Check if permission is a Bluetooth-related permission
  bool _isBluetoothPermission(Permission permission) {
    return permission == Permission.bluetoothConnect ||
        permission == Permission.bluetoothScan ||
        permission == Permission.bluetooth;
  }

  /// Check if permission is a Location-related permission
  bool _isLocationPermission(Permission permission) {
    return permission == Permission.location ||
        permission == Permission.locationWhenInUse ||
        permission == Permission.locationAlways;
  }

  /// Convert Geolocator's LocationPermission to permission_handler's PermissionStatus.
  ///
  /// [LocationPermission.whileInUse] and [LocationPermission.always] both count
  /// as granted (Always is no longer requested).
  PermissionStatus _convertLocationPermissionStatus(
    LocationPermission locationPermission,
  ) {
    return switch (locationPermission) {
      LocationPermission.denied => PermissionStatus.denied,
      LocationPermission.deniedForever => PermissionStatus.permanentlyDenied,
      LocationPermission.whileInUse => PermissionStatus.granted,
      LocationPermission.always => PermissionStatus.granted,
      LocationPermission.unableToDetermine => PermissionStatus.denied,
    };
  }

  /// Convert native iOS Bluetooth authorization status to PermissionStatus
  PermissionStatus _convertNativeBluetoothStatus(String nativeStatus) {
    return switch (nativeStatus) {
      'granted' => PermissionStatus.granted,
      'denied' =>
        PermissionStatus.permanentlyDenied, // iOS denied = permanently denied
      'restricted' => PermissionStatus.restricted,
      'notDetermined' => PermissionStatus.denied, // Not yet asked
      _ => PermissionStatus.denied,
    };
  }

  /// Check if Bluetooth system service is enabled
  ///
  /// Returns true if Bluetooth is turned on at the system level,
  /// independent of app permission status.
  ///
  /// Platform-specific:
  /// - Android: Checks BluetoothAdapter.isEnabled
  /// - iOS: Always returns true (iOS doesn't expose Bluetooth service status)
  Future<bool> isBluetoothServiceEnabled() async {
    if (!Platform.isAndroid) {
      // iOS doesn't expose Bluetooth service status
      return true;
    }

    try {
      // Use FlutterBluePlus to check Bluetooth adapter state
      final adapterState = await FlutterBluePlus.adapterState.first.timeout(
        const Duration(seconds: 2),
      );
      final isEnabled = adapterState == BluetoothAdapterState.on;
      _log.fine('Bluetooth service enabled: $isEnabled');
      return isEnabled;
    } catch (e, st) {
      _log.warning('Failed to check Bluetooth service status', e, st);
      // Assume disabled if unable to check
      return false;
    }
  }

  /// Check if Location system service is enabled
  ///
  /// Returns true if Location services are turned on at the system level,
  /// independent of app permission status.
  ///
  /// Platform-specific:
  /// - Android: Checks LocationManager.isLocationEnabled
  /// - iOS: Checks CLLocationManager.locationServicesEnabled
  Future<bool> isLocationServiceEnabled() async {
    try {
      if (Platform.isIOS) {
        // Use iOS-specific handler
        return await _iosHandler.isLocationServicesEnabled();
      }

      // Android: Check location service status
      final serviceStatus = await Permission.location.serviceStatus;
      final isEnabled = serviceStatus.isEnabled;
      _log.fine('Location service enabled: $isEnabled');
      return isEnabled;
    } catch (e, st) {
      _log.warning('Failed to check Location service status', e, st);
      // Platform-specific default
      if (Platform.isIOS) {
        // Assume enabled on iOS if unable to check
        return true;
      } else {
        // Assume disabled on Android if unable to check
        return false;
      }
    }
  }

  /// Get platform-specific required permissions
  ///
  /// Returns different permission lists based on platform and OS version:
  /// - Android 12+ (API 31+): bluetoothConnect, bluetoothScan, locationWhenInUse, notification
  /// - Android 7-11 (API 24-30): bluetooth, location, notification
  /// - iOS 14+: bluetooth, locationWhenInUse, notification
  Future<List<Permission>> getRequiredPermissionsAsync() async {
    if (Platform.isAndroid) {
      // Use AndroidPermissionHandler for proper API level detection
      final androidHandler = AndroidPermissionHandler();
      return await androidHandler.getRequiredPermissions();
    } else if (Platform.isIOS) {
      return [
        Permission.bluetooth,
        Permission.locationWhenInUse,
        Permission.notification,
      ];
    } else {
      throw UnsupportedError(
        'Platform not supported: ${Platform.operatingSystem}',
      );
    }
  }

  /// Get platform-specific required permissions (synchronous version)
  ///
  /// Returns different permission lists based on platform and OS version:
  /// - Android: Defaults to Android 12+ permissions (use getRequiredPermissionsAsync for accurate detection)
  /// - iOS 14+: bluetooth, locationWhenInUse, notification
  ///
  /// Note: On Android, this assumes API 31+ by default. For accurate API level detection,
  /// use [getRequiredPermissionsAsync] instead.
  List<Permission> getRequiredPermissions() {
    if (Platform.isAndroid) {
      // Default to Android 12+ permissions for sync version
      // Use getRequiredPermissionsAsync() for accurate API level detection
      return [
        Permission.bluetoothConnect,
        Permission.bluetoothScan,
        Permission.locationWhenInUse,
        Permission.notification,
        Permission.microphone,
      ];
    } else if (Platform.isIOS) {
      return [
        Permission.bluetooth,
        Permission.locationWhenInUse,
        Permission.notification,
        Permission.microphone,
      ];
    } else {
      throw UnsupportedError(
        'Platform not supported: ${Platform.operatingSystem}',
      );
    }
  }

  /// Check if permission can be requested
  ///
  /// Returns false if permission is permanently denied (requires Settings).
  /// Returns true if permission can be requested via standard dialog.
  /// On Android `status` never reports permanentlyDenied, so this is always
  /// true there; the `request()` result says whether Settings is needed.
  ///
  /// [permission] - The permission to check
  Future<bool> canRequestPermission(Permission permission) async {
    try {
      final status = await permission.status;

      // Permanently denied permissions cannot be requested
      if (status.isPermanentlyDenied) {
        return false;
      }

      // All other statuses can be requested
      return true;
    } catch (e, st) {
      _log.warning(
        'Failed to check if permission can be requested: $permission',
        e,
        st,
      );
      // Default to true (assume can request) if check fails
      return true;
    }
  }
}
