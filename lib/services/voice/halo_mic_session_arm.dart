/// Policy for arming Halo Lua mic after speaker / Audio-TX may own GATT.
///
/// Hot restart + hybrid downlink often starts comfort LC3 TX before
/// `startListening`. Competing GATT writes then time out (`ERROR_GATT_WRITE_
/// REQUEST_BUSY`) and the mic never starts — button/conversing hears silence.
abstract final class HaloMicSessionArm {
  HaloMicSessionArm._();

  /// Attempts for [startListening] after stopPlayback / stopListening.
  static const int startListeningMaxAttempts = 3;

  /// Delay between startListening retries.
  static const Duration startListeningRetryDelay = Duration(milliseconds: 350);

  /// Max wait for native Halo TX to drain after stopPlayback.
  static const Duration txDrainTimeout = Duration(milliseconds: 1500);

  /// Whether [error] looks like Android GATT busy / write timeout.
  static bool isGattBusyOrTimeout(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('gatt') ||
        text.contains('busy') ||
        text.contains('201') ||
        text.contains('timeout') ||
        text.contains('future not completed');
  }

  /// 0-based attempt index → whether another startListening try is allowed.
  static bool shouldRetryStartListening({
    required int attemptIndex,
    required Object error,
    int maxAttempts = startListeningMaxAttempts,
  }) {
    if (attemptIndex < 0) {
      return false;
    }
    if (attemptIndex + 1 >= maxAttempts) {
      return false;
    }
    return isGattBusyOrTimeout(error);
  }
}
