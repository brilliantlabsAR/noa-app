import 'dart:async';

/// Bounded retry for Android `ERROR_GATT_WRITE_REQUEST_BUSY` (201).
///
/// One outstanding GATT write per client — Dart control writes can collide with
/// the Halo LC3 pacer burst and need the same busy-retry the native path has.
abstract final class BleGattBusyRetry {
  BleGattBusyRetry._();

  /// Total attempts = 1 + [maxRetries].
  static const int maxRetries = 3;

  /// Linear backoff base (40/80/120 ms) — stays inside one LC3 frame batch.
  static const Duration baseBackoff = Duration(milliseconds: 40);

  /// Linear backoff base (150/300/450 ms) when Halo's Lua RX queue is full.
  /// The queue drains only when the Lua VM runs again (it may be in a
  /// `frame.sleep` / render), so the busy 40 ms step is too short.
  static const Duration queueFullBackoff = Duration(milliseconds: 150);

  /// True for the Android busy-write rejection (any wrapper/prefix).
  static bool isBusyError(Object error) {
    final text = error.toString();
    return text.contains('ERROR_GATT_WRITE_REQUEST_BUSY') ||
        text.contains('returned 201');
  }

  /// True when Halo firmware ≥0.8.10 refused the write because its Lua RX
  /// frame queue is full (ATT 0x11 Insufficient Resources — "retry later").
  ///
  /// flutter_blue_plus: Android `android-code: 17 | GATT_INSUFFICIENT_RESOURCES`,
  /// iOS `ios-code: 17 | …` (CBATTError.insufficientResources).
  static bool isQueueFullError(Object error) {
    final text = error.toString();
    final lower = text.toLowerCase();
    return lower.contains('insufficient_resources') ||
        lower.contains('insufficient resources') ||
        text.contains('android-code: 17 |') ||
        text.contains('ios-code: 17 |');
  }

  /// Runs [write], retrying only on [isBusyError] / [isQueueFullError]. Other
  /// errors and exhaustion rethrow the last error. [onRetry] receives the
  /// 1-based attempt about to run.
  static Future<T> run<T>(
    Future<T> Function() write, {
    int maxRetries = maxRetries,
    Duration baseBackoff = baseBackoff,
    Duration queueFullBackoff = queueFullBackoff,
    Future<void> Function(Duration duration)? sleep,
    void Function(int attempt, Object error)? onRetry,
  }) async {
    final wait = sleep ?? _defaultSleep;
    var attempt = 0;
    while (true) {
      attempt += 1;
      try {
        return await write();
      } catch (e) {
        final queueFull = isQueueFullError(e);
        if ((!queueFull && !isBusyError(e)) || attempt > maxRetries) {
          rethrow;
        }
        onRetry?.call(attempt + 1, e);
        await wait((queueFull ? queueFullBackoff : baseBackoff) * attempt);
      }
    }
  }

  static Future<void> _defaultSleep(Duration duration) =>
      Future<void>.delayed(duration);
}
