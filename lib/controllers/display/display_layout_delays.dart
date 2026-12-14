/// Settle delays between Halo display BLE commands (Lua main-loop pacing).
abstract final class DisplayLayoutDelays {
  static const afterSetLayoutBeforeClear = Duration(milliseconds: 100);
  static const afterClearBeforeContent = Duration(milliseconds: 100);
  static const afterSetLayoutBeforeIsb = Duration(milliseconds: 250);
  static const afterRecoverClear = Duration(milliseconds: 200);
  static const afterRecoverLayout = Duration(milliseconds: 150);
  static const persistentTextInterStrip = Duration(milliseconds: 300);
  static const textLockRevert = Duration(seconds: 3);

  /// Auto-clear latched image display so standby silence clock can advance.
  static const imageLockRevert = Duration(seconds: 45);
  static const infoBatchDefault = Duration(milliseconds: 1500);
  static const statusLockAfterInfo = Duration(milliseconds: 1200);

  /// Anti-flash delay after image/encounter ISB when the *next* displacing command
  /// is already queued. Does not limit how long image/encounter stays on screen —
  /// content persists until an explicit layout change (clear, text, exit, etc.).
  static const contentBreathHold = Duration(milliseconds: 1200);
}
