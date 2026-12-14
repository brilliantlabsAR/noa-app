import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:permission_handler/permission_handler.dart';

part 'permission_result.freezed.dart';

@freezed
sealed class PermissionResult with _$PermissionResult {
  const factory PermissionResult({
    /// The permission being checked
    required Permission permission,

    /// Current permission status from permission_handler
    required PermissionStatus status,

    /// Whether the system service is enabled (Bluetooth on, Location services on)
    /// Always true for iOS if permission granted
    @Default(true) bool serviceEnabled,

    /// Whether the app can request this permission (not permanently denied)
    required bool canRequest,

    /// Whether this permission is required for app functionality
    @Default(true) bool isRequired,
  }) = _PermissionResult;

  const PermissionResult._();

  /// Whether permission is granted by user
  bool get isGranted => status.isGranted || status.isLimited;

  /// Whether permission is denied (but can still be requested)
  bool get isDenied => status.isDenied;

  /// Whether permission is permanently denied (requires Settings)
  bool get isPermanentlyDenied => status.isPermanentlyDenied;

  /// Whether permission is fully functional (granted AND service enabled)
  bool get isFullyEnabled => isGranted && serviceEnabled;

  /// Whether user needs to enable system service (Bluetooth, Location, etc.)
  bool get needsSystemSettings => isGranted && !serviceEnabled;

  /// Whether user needs to grant permission
  bool get needsPermission => !isGranted;

  /// User-friendly status message
  String get statusMessage {
    if (isFullyEnabled) {
      return 'Granted';
    } else if (needsSystemSettings) {
      return 'Enable in system settings';
    } else if (isPermanentlyDenied) {
      return 'Denied - Open app settings';
    } else if (isDenied) {
      return 'Denied';
    } else {
      return 'Not requested';
    }
  }

  /// User-friendly permission name
  String get permissionName {
    return switch (permission) {
      Permission.bluetoothConnect ||
      Permission.bluetoothScan ||
      Permission.bluetooth => 'Bluetooth',
      Permission.location ||
      Permission.locationWhenInUse ||
      Permission.locationAlways => 'Location',
      Permission.notification => 'Notifications',
      _ => permission.toString().split('.').last,
    };
  }
}
