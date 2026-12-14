/// Halo glasses battery thresholds and copy for in-app alerts.
abstract final class HaloBatteryConstants {
  HaloBatteryConstants._();

  /// Show a low-battery warning at or below this level.
  static const int lowBatteryThresholdPercent = 20;

  /// Re-arm the low-battery warning after level rises above this (hysteresis).
  static const int lowBatteryClearThresholdPercent = 25;

  static String lowBatteryMessage(int percent) =>
      'Halo battery is low ($percent%). Charge your glasses soon.';
  static String lowBatteryAlertTitle = 'Halo battery is low';
}
