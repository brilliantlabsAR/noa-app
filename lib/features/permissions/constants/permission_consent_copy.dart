import 'package:noa/features/permissions/models/app_permission_kind.dart';

/// Copy for the in-app permission consent sheet (pre-consent, not OS dialogs).
abstract final class PermissionConsentCopy {
  static const title = 'Permissions Noa uses';
  static const subtitle =
      'These help Noa work with Halo, voice, and the map. '
      'We only ask the system when a feature needs access — you can change '
      'these anytime.';
  static const continueLabel = 'Continue';

  static String labelFor(AppPermissionKind kind) {
    return switch (kind) {
      AppPermissionKind.notifications => 'Notifications',
      AppPermissionKind.bluetooth => 'Bluetooth',
      AppPermissionKind.microphone => 'Microphone',
      AppPermissionKind.locationWhenInUse => 'Location (while using app)',
    };
  }

  static String whyFor(AppPermissionKind kind) {
    return switch (kind) {
      AppPermissionKind.notifications =>
        'Hatch alerts, friend invites, and game updates.',
      AppPermissionKind.bluetooth => 'Connect and control your Halo glasses.',
      AppPermissionKind.microphone =>
        'Talk to Noa and complete voice enrollment.',
      AppPermissionKind.locationWhenInUse =>
        'Show your avatar on the map and nearby friends.',
    };
  }

  static const sheetPermissions = <AppPermissionKind>[
    AppPermissionKind.notifications,
    AppPermissionKind.bluetooth,
    AppPermissionKind.microphone,
    AppPermissionKind.locationWhenInUse,
  ];

  /// Label shown instead of a toggle for mandatory permissions.
  static const requiredLabel = 'Required';

  /// No sheet permission is mandatory today: location only turns on the map
  /// and place answers, so it gets a normal toggle like the others.
  static bool isRequired(AppPermissionKind kind) {
    return false;
  }
}
