import 'dart:io';

import 'package:logging/logging.dart';
import 'package:permission_handler/permission_handler.dart';

final _log = Logger("IOSPermissionHandler");

/// iOS-specific permission handling
///
/// Handles iOS-specific permission behaviors:
/// - Location permission .limited status (partial location access)
/// - Bluetooth auto-request on first usage
/// - Location services check via serviceStatus
class IOSPermissionHandler {
  /// Check if location permission is in limited state
  /// (User granted partial location access)
  ///
  /// iOS 14+ allows users to grant limited location access,
  /// which should be treated as granted for our purposes.
  Future<bool> isLocationLimited() async {
    if (!Platform.isIOS) {
      _log.warning('isLocationLimited called on non-iOS platform');
      return false;
    }

    try {
      final status = await Permission.locationWhenInUse.status;
      // Check if status is limited (iOS-specific)
      return status == PermissionStatus.limited;
    } catch (e, stackTrace) {
      _log.warning(
        'Failed to check location limited status: $e',
        e,
        stackTrace,
      );
      return false;
    }
  }

  /// Treat limited location permission as granted
  ///
  /// On iOS, limited location access is sufficient for Bluetooth
  /// scanning and our app's needs. This method always returns true
  /// to indicate that limited should be treated as granted.
  bool shouldTreatLimitedAsGranted() => true;

  /// Check if Bluetooth permission will be auto-requested
  ///
  /// iOS automatically requests Bluetooth permission on first usage,
  /// so we don't need to explicitly request it in our permission flow.
  /// This method always returns true to indicate auto-request behavior.
  bool isBluetoothAutoRequested() => true;

  /// Check if location services are enabled at the system level
  ///
  /// Returns true if Location services are enabled in Settings,
  /// independent of app permission status.
  Future<bool> isLocationServicesEnabled() async {
    if (!Platform.isIOS) {
      _log.warning('isLocationServicesEnabled called on non-iOS platform');
      return true; // Assume enabled for non-iOS
    }

    try {
      final serviceStatus = await Permission.locationWhenInUse.serviceStatus;
      return serviceStatus.isEnabled;
    } catch (e, stackTrace) {
      _log.warning('Failed to check iOS Location services: $e', e, stackTrace);
      return true; // Assume enabled if unable to check
    }
  }

  /// Check if a location permission status should be treated as granted
  ///
  /// On iOS, both .granted and .limited statuses are acceptable.
  ///
  /// [status] - The permission status to check
  bool isLocationStatusGranted(PermissionStatus status) {
    return status == PermissionStatus.granted ||
        (shouldTreatLimitedAsGranted() && status == PermissionStatus.limited);
  }
}
