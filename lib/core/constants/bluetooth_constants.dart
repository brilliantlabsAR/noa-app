/// Single source of truth for all Bluetooth-related constants.
///
/// This file consolidates timeout values, retry limits, and configuration
/// parameters that were previously scattered across multiple Bluetooth service files.
library;

/// Bluetooth connection, scanning, and operation constants.
///
/// Consolidates all timeout, retry, and configuration values used throughout
/// the Bluetooth system. These values have been tuned for Frame/Halo device
/// connectivity and should be modified carefully.
class BluetoothConstants {
  BluetoothConstants._(); // Private constructor to prevent instantiation

  // ==================== CONNECTION TIMEOUTS ====================

  /// Maximum time to wait for initial device connection.
  ///
  /// Used during first connection attempt. If connection doesn't complete
  /// within this timeframe, the attempt is aborted and user is notified.
  static const Duration connectionTimeout = Duration(seconds: 30);

  /// Maximum time to wait for bonding/pairing to complete.
  ///
  /// Android Bluetooth bonding can take significant time depending on
  /// device state and Bluetooth stack load.
  static const Duration bondingTimeout = Duration(seconds: 45);

  /// Maximum time to wait for pairing process.
  ///
  /// Covers the full pairing flow including user interaction if needed.
  static const Duration pairingTimeout = Duration(seconds: 60);

  /// Timeout for connecting during auto-reconnect attempts.
  ///
  /// Shorter than initial connection to fail fast during reconnection.
  static const Duration reconnectConnectionTimeout = Duration(seconds: 10);

  // ==================== SCAN TIMEOUTS ====================

  /// Default scan timeout for general device discovery.
  ///
  /// Used when scanning for any Frame/Halo devices in the area.
  static const Duration scanTimeout = Duration(seconds: 10);

  /// Quick scan timeout for targeted device search.
  ///
  /// Used when looking for a specific device (e.g., during reconnection).
  /// Shorter to fail fast if device isn't advertising.
  static const Duration quickScanTimeout = Duration(seconds: 3);

  /// Tiered reconnect scan durations (system-device check runs first).
  static const Duration reconnectScanTier1 = Duration(seconds: 5);
  static const Duration reconnectScanTier2 = Duration(seconds: 12);
  static const Duration reconnectScanTier3 = Duration(seconds: 20);

  /// Short scan timeout for connection setup.
  ///
  /// Used during connection process to verify device is still advertising.
  static const Duration shortScanTimeout = Duration(seconds: 2);

  /// Extended scan timeout for firmware update (DFU) device detection.
  ///
  /// DFU devices may take longer to start advertising after reboot.
  static const Duration dfuScanTimeout = Duration(seconds: 30);

  /// Fallback scan timeout when standard scanning fails.
  ///
  /// Allows more time for devices to appear in challenging RF environments.
  static const Duration fallbackScanTimeout = Duration(seconds: 8);

  /// Minimum interval between consecutive scans.
  ///
  /// Prevents excessive Bluetooth adapter usage and battery drain.
  static const Duration minScanInterval = Duration(milliseconds: 100);

  /// Delay before stopping scan to ensure results are processed.
  ///
  /// Gives time for scan result callbacks to complete.
  static const Duration scanStopDelay = Duration(milliseconds: 100);

  /// Maximum duration for endless discovery scans before showing timeout UX.
  static const Duration maxEndlessScanDuration = Duration(seconds: 90);

  // ==================== RECONNECTION SETTINGS ====================

  /// Maximum number of auto-reconnect attempts before giving up.
  ///
  /// Prevents infinite reconnection loops while allowing reasonable recovery
  /// from temporary connection issues.
  static const int maxReconnectAttempts = 3;

  /// Total timeout for auto-reconnect sequence.
  ///
  /// After this duration, auto-reconnect gives up regardless of attempts.
  /// Prevents indefinite reconnection attempts.
  static const Duration autoReconnectTotalTimeout = Duration(seconds: 30);

  /// Delay schedule for iOS reconnection attempts.
  ///
  /// Progressively longer delays between attempts to avoid hammering
  /// the Bluetooth stack. Last entry won't be used due to total timeout.
  static const List<Duration> iosReconnectDelays = [
    Duration(seconds: 2), // First retry after 2s
    Duration(seconds: 10), // Second retry after 10s
    Duration(seconds: 20), // Third retry after 20s
    Duration(seconds: 30), // Fourth retry (won't be reached due to timeout)
  ];

  /// Delay schedule for Android reconnection attempts.
  ///
  /// Android requires longer delays due to GATT cleanup requirements.
  /// Progressive backoff helps Android Bluetooth stack recover.
  static const List<Duration> androidReconnectDelays = [
    Duration(seconds: 3), // First retry after 3s (GATT cleanup)
    Duration(seconds: 12), // Second retry after 12s
    Duration(seconds: 25), // Third retry after 25s
  ];

  /// Short delay before retry after LINK_SUPERVISION_TIMEOUT.
  ///
  /// This error often means device went to sleep naturally. Quick retry
  /// attempts to wake it via advertising packets.
  static const Duration supervisionTimeoutRetryDelay = Duration(seconds: 1);

  /// Delay before retry after other connection failures.
  ///
  /// Allows Bluetooth stack to recover from error state.
  static const Duration generalRetryDelay = Duration(seconds: 5);

  // ==================== PLATFORM-SPECIFIC DELAYS ====================

  /// Android GATT cleanup delay after disconnection.
  ///
  /// Android Bluetooth stack needs time to clean up GATT cache after
  /// disconnection. Immediate reconnection can fail or cause state issues.
  static const Duration androidGattCleanupDelay = Duration(seconds: 5);

  /// Minimum delay between Android disconnect and reconnect.
  ///
  /// Ensures GATT cache is cleared before attempting new connection.
  static const Duration androidDisconnectDelay = Duration(seconds: 2);

  /// Delay for Android retries during connection.
  ///
  /// Allows GATT cache to clear between retry attempts.
  static const Duration androidRetryDelay = Duration(seconds: 3);

  /// iOS state restoration timeout.
  ///
  /// Maximum time to wait for iOS to restore Bluetooth state after app restart.
  /// iOS may automatically reconnect to peripherals that were connected when
  /// app was terminated.
  static const Duration iosRestorationTimeout = Duration(seconds: 15);

  /// Delay after triggering iOS Bluetooth enable.
  ///
  /// Gives iOS time to enable Bluetooth before attempting operations.
  static const Duration iosBluetoothEnableDelay = Duration(seconds: 1);

  // ==================== DEVICE BEHAVIOR TIMEOUTS ====================

  /// Timeout after which device is considered to have naturally gone to sleep.
  ///
  /// Frame/Halo devices sleep after 15-18 seconds of inactivity to save power.
  /// This is NORMAL behavior and not an error. Device can be woken by tapping.
  static const Duration deviceSleepTimeout = Duration(seconds: 18);

  /// Polling interval when device is sleeping.
  ///
  /// How often to check for device wake-up when in sleep state.
  static const Duration sleepingPollInterval = Duration(seconds: 5);

  /// Polling interval when device is offline.
  ///
  /// How often to check for device availability when disconnected.
  static const Duration offlinePollInterval = Duration(seconds: 30);

  // ==================== RETRY LIMITS ====================

  /// Maximum connection retry attempts during initial connection.
  ///
  /// Allows one retry for transient connection failures.
  static const int maxConnectionAttempts = 2;

  /// Maximum scan retry attempts when scanning fails.
  ///
  /// Accounts for temporary Bluetooth adapter issues.
  static const int maxScanRetryAttempts = 3;

  /// Maximum consecutive connection failures before considering device reset.
  ///
  /// High failure count suggests device may have been reset/unpaired and
  /// needs manual recovery.
  static const int maxConsecutiveFailures = 5;

  /// Maximum empty scans before resetting scan strategy.
  ///
  /// Too many empty scans suggests Bluetooth adapter issue or device is
  /// permanently offline.
  static const int maxEmptyScansBeforeReset = 3;

  // ==================== ERROR DETECTION WINDOWS ====================

  /// Time window for detecting device reset patterns.
  ///
  /// If multiple specific errors occur within this window, device is
  /// considered to have been reset/unpaired.
  static const Duration resetDetectionWindow = Duration(minutes: 10);

  /// Time window for empty scan reset detection.
  ///
  /// If too many empty scans occur within this window, scanning strategy
  /// is reset to recover from potential Bluetooth adapter issues.
  static const Duration emptyScanResetWindow = Duration(minutes: 5);

  // ==================== STATE MANAGEMENT ====================

  /// Delay for batching state updates.
  ///
  /// Coalesces rapid state changes to avoid excessive UI rebuilds.
  /// Only meaningful changes trigger actual state updates.
  static const Duration stateBatchDelay = Duration(milliseconds: 50);

  /// Delay for processing state changes.
  ///
  /// Brief pause to ensure state change callbacks complete before
  /// processing dependent operations.
  static const Duration stateProcessingDelay = Duration(milliseconds: 100);

  // ==================== SCRIPT & FIRMWARE UPLOAD ====================

  /// Timeout for complete script upload sequence.
  ///
  /// Covers uploading all script files including retries.
  static const Duration scriptUploadTimeout = Duration(minutes: 2);

  /// Timeout for complete firmware update sequence.
  ///
  /// Covers DFU connection, firmware transfer, and device reboot.
  static const Duration firmwareUpdateTimeout = Duration(minutes: 5);

  /// Delay between script upload chunks.
  ///
  /// Prevents overwhelming device Lua VM during script upload.
  static const Duration scriptChunkDelay = Duration(milliseconds: 100);

  // ==================== SERVICE DISCOVERY ====================

  /// Timeout for BLE service discovery operation.
  ///
  /// Used when discovering GATT services after connection.
  static const Duration serviceDiscoveryTimeout = Duration(seconds: 5);

  /// Shorter service discovery timeout for quick operations.
  ///
  /// Used during connection verification.
  static const Duration quickServiceDiscoveryTimeout = Duration(seconds: 3);

  // ==================== BONDING/PAIRING ====================

  /// Delay between bonding check attempts.
  ///
  /// How often to poll bonding state while waiting for pairing to complete.
  static const Duration bondingCheckDelay = Duration(milliseconds: 500);

  /// Shorter delay between pairing state checks.
  ///
  /// Used during active pairing process for responsive UI updates.
  static const Duration pairingCheckDelay = Duration(milliseconds: 300);

  /// Delay before testing connection after pairing.
  ///
  /// Allows Bluetooth stack to finalize pairing before connection test.
  static const Duration postPairingTestDelay = Duration(seconds: 3);

  // ==================== SCAN RETRY DELAYS ====================

  /// Base delay for scan retry with exponential backoff.
  ///
  /// Starting delay that increases exponentially with each retry.
  static const Duration scanRetryBaseDelay = Duration(seconds: 2);

  /// Maximum delay for scan retry with exponential backoff.
  ///
  /// Caps the exponential backoff to prevent excessive wait times.
  static const Duration scanRetryMaxDelay = Duration(seconds: 8);

  // ==================== PLATFORM CHANNELS ====================

  /// Method channel served by the iOS `FrameBluetoothManager` (permission
  /// state and peripheral restoration). The native side uses the same name.
  static const String frameBluetoothChannel =
      'xyz.brilliant.noa/frame_bluetooth';

  // ==================== HELPER METHODS ====================

  /// Get platform-appropriate reconnect delay for given attempt number.
  ///
  /// Returns progressive delay based on platform (iOS vs Android) and
  /// attempt number. Android gets longer delays due to GATT requirements.
  ///
  /// [attemptNumber]: Zero-indexed attempt number (0 = first attempt)
  /// [isAndroid]: Whether running on Android platform
  static Duration getReconnectDelay(int attemptNumber, bool isAndroid) {
    final delays = isAndroid ? androidReconnectDelays : iosReconnectDelays;
    if (attemptNumber >= delays.length) {
      return delays.last;
    }
    return delays[attemptNumber];
  }

  /// Get scan retry delay with exponential backoff.
  ///
  /// Calculates delay for scan retry with exponential backoff, capped at
  /// maximum delay.
  ///
  /// [attempt]: Zero-indexed attempt number (0 = first retry)
  static Duration getScanRetryDelay(int attempt) {
    final multiplier = 1 << attempt; // 2^attempt
    final delay = Duration(
      milliseconds: scanRetryBaseDelay.inMilliseconds * multiplier,
    );

    // Cap at max delay
    if (delay > scanRetryMaxDelay) {
      return scanRetryMaxDelay;
    }
    return delay;
  }

  /// Check if connection error suggests device went to sleep naturally.
  ///
  /// LINK_SUPERVISION_TIMEOUT typically means device went to sleep after
  /// 15-18 seconds of inactivity. This is normal Frame/Halo behavior.
  ///
  /// [errorString]: Error message from connection failure
  /// [timeSinceActivity]: Duration since last device activity
  static bool isNaturalSleepError(
    String errorString,
    Duration? timeSinceActivity,
  ) {
    final hasLinkTimeout = errorString.toUpperCase().contains(
      'LINK_SUPERVISION_TIMEOUT',
    );
    final passedSleepTime =
        timeSinceActivity != null && timeSinceActivity >= deviceSleepTimeout;

    return hasLinkTimeout && passedSleepTime;
  }

  /// Check if enough time has passed for Android GATT cleanup.
  ///
  /// Returns true if sufficient time has elapsed since disconnection to
  /// safely attempt reconnection on Android.
  ///
  /// [lastDisconnectTime]: When device was last disconnected
  static bool isAndroidGattCleanupComplete(DateTime? lastDisconnectTime) {
    if (lastDisconnectTime == null) return true;

    final elapsed = DateTime.now().difference(lastDisconnectTime);
    return elapsed >= androidGattCleanupDelay;
  }

  // ==================== USER-FACING MESSAGES ====================

  static const String haloPairingHoldInstruction =
      'Press and hold the button next to the light. You will hear a chime at '
      'about 2 seconds — keep holding (releasing then turns Halo off). At about '
      '5 seconds you will hear another chime; release then. The light should '
      'blink faster — that is pairing mode.';

  /// Shown when BLE service discovery fails because Halo is not in pairing mode
  /// or is already connected to another phone (incomplete GATT services).
  static const String incompleteServicesUserMessage =
      'Halo is not ready to pair. Put Halo in pairing mode: '
      '$haloPairingHoldInstruction If Halo is connected to another phone, '
      'disconnect it there first, then try again.';

  /// Shown when a connect times out. Halo silently drops a phone it has no
  /// bond for while its pairing window is closed, so a plain timeout is often
  /// "not paired" (another phone paired it, or Halo was removed in Bluetooth
  /// settings) rather than "out of range". The window lasts ~60 s.
  static const String connectTimeoutUserMessage =
      "Halo didn't answer. If Halo was paired with another phone, or you "
      'removed it from Bluetooth settings: if this phone still lists Halo in '
      'Bluetooth settings, forget it there first. Then put Halo in pairing '
      'mode: $haloPairingHoldInstruction Then try again within a minute. '
      'Otherwise '
      'make sure Halo is on and nearby, then try again.';

  /// Returns true when the error indicates Halo was found but not pairable.
  static bool isIncompleteServicesError(String error) {
    return error.toLowerCase().contains('incomplete set of services');
  }

  /// Shown when the OS Bluetooth permission is denied — scanning is
  /// impossible until the user grants it from system Settings.
  /// Lua reported repeated "Failed to exit power save mode" / DISPLAY_WAKE_FAIL:
  /// camera and display (shared I2C bus) will not wake; only a restart clears
  /// it. Shown in the Settings connection panel like other Halo errors.
  static const String haloWakeFaultUserMessage =
      "Halo isn't waking up (camera and display). Restart it: hold the "
      'button, plug in the charger while holding, then let go. When it '
      'restarts, reconnect here.';

  static const String bluetoothPermissionDeniedMessage =
      'Noa needs Bluetooth permission to find your Halo. '
      'Allow Bluetooth for Noa in Settings, then scan again.';

  /// Returns true when a user-facing message is the BT-permission error, so
  /// UI can offer an "Open Settings" CTA instead of a plain retry.
  static bool isBluetoothPermissionMessage(String message) {
    return message == bluetoothPermissionDeniedMessage;
  }

  /// Returns true when a user-facing message should show pairing guidance.
  static bool isPairingGuidanceMessage(String message) {
    final lower = message.toLowerCase();
    return isIncompleteServicesError(lower) || lower.contains('pairing mode');
  }

  /// Calculate remaining Android GATT cleanup delay.
  ///
  /// Returns Duration to wait before reconnection is safe, or Duration.zero
  /// if cleanup is complete.
  ///
  /// [lastDisconnectTime]: When device was last disconnected
  static Duration remainingAndroidGattDelay(DateTime? lastDisconnectTime) {
    if (lastDisconnectTime == null) return Duration.zero;

    final elapsed = DateTime.now().difference(lastDisconnectTime);
    final remaining = androidGattCleanupDelay - elapsed;

    return remaining.isNegative ? Duration.zero : remaining;
  }
}
