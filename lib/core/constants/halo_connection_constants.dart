/// How the app tells the backend a Halo is connected
/// (`POST /api/devices/halo/connected/`). The server counts an account as a
/// Halo owner for 3 days after the last report (Posts & Chat), and grants
/// the first-Halo promo once per account and Halo.
abstract final class HaloConnectionConstants {
  HaloConnectionConstants._();

  /// At most one report per account and Halo in this window, on connect and
  /// as a refresh while the Halo stays connected: well inside the 3 days,
  /// without a call on every Bluetooth reconnect.
  static const Duration reportInterval = Duration(hours: 6);

  /// Waits before trying a failed report again (while still connected).
  static const List<Duration> retryDelays = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];
}
