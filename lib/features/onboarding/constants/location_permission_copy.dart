/// User-facing copy for the when-in-use location ask. Location is optional:
/// the copy never says the app needs it to run.
abstract final class LocationPermissionCopy {
  LocationPermissionCopy._();

  static const gateTitle = 'Allow location?';
  static const gateServicesOffTitle = 'Turn on Location Services';

  static const gateSoftMessage =
      'NOA uses your location while the app is open to show you, friends, '
      'and encounters on the world map, and to answer questions about places '
      "near you. Without it, NOA still works, but can't show the map or tell "
      'you anything about where you are.';

  static const gateServicesOffMessage =
      'NOA places you and nearby players on the world map. Turn on '
      'Location Services in system settings to see it. You can keep using '
      'NOA without it.';

  static const gateHardMessage =
      'Location access is off. To see the map, open Settings, choose While '
      'Using for NOA, then come back. You can keep using NOA without it.';

  static const allowLocation = 'Allow location';
  static const openSettings = 'Open Settings';
  static const checkAgain = "I've enabled it — check again";
  static const notNow = 'Not now';
}
