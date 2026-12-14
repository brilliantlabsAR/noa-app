import 'dart:async';

import 'package:brilliant_ble/brilliant_connection_state.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:logging/logging.dart';

/// Utility for retrying Bluetooth operations with exponential backoff
///
/// Provides consistent retry logic across all Frame device communication,
/// including connection verification, timeout handling, and error categorization.
class BluetoothRetryHelper {
  static final _log = Logger('BluetoothRetryHelper');

  /// Retry a Bluetooth operation with exponential backoff
  ///
  /// [operation] - The async operation to retry
  /// [device] - The Brilliant device (for connection verification)
  /// [operationName] - Human-readable operation name for logging
  /// [maxRetries] - Maximum retry attempts (default: 3)
  /// [timeout] - Timeout per attempt (default: 5 seconds)
  /// [verifyConnection] - Check device connection before retry (default: true)
  ///
  /// Throws [TimeoutException] if operation times out
  /// Throws [StateError] if device disconnects during retry
  /// Rethrows other exceptions after exhausting retries
  static Future<T> withRetry<T>({
    required Future<T> Function() operation,
    required BrilliantDevice device,
    required String operationName,
    int maxRetries = 3,
    Duration timeout = const Duration(seconds: 5),
    bool verifyConnection = true,
  }) async {
    int attempts = 0;
    Exception? lastException;

    while (attempts <= maxRetries) {
      attempts++;

      // Verify device is still connected before retry
      if (verifyConnection && attempts > 1) {
        final isConnected = await isDeviceReady(device);
        if (!isConnected) {
          throw StateError(
            'Device disconnected during $operationName (attempt $attempts)',
          );
        }
      }

      try {
        _log.fine(
          'Attempting $operationName (attempt $attempts/${maxRetries + 1})',
        );

        final result = await operation().timeout(timeout);

        if (attempts > 1) {
          _log.info('✅ $operationName succeeded after $attempts attempts');
        }

        return result;
      } on TimeoutException catch (e) {
        lastException = e;
        _log.warning(
          '⏱️ $operationName timed out (attempt $attempts/${maxRetries + 1})',
        );
      } on StateError catch (e) {
        // Device state errors are not retriable
        _log.severe('❌ $operationName failed: device state error: $e');
        rethrow;
      } catch (e) {
        lastException = e is Exception ? e : Exception(e.toString());
        _log.warning(
          '⚠️ $operationName failed (attempt $attempts/${maxRetries + 1}): $e',
        );
      }

      // Exponential backoff before retry (except on last attempt)
      if (attempts <= maxRetries) {
        final delayMs = 100 * (1 << (attempts - 1)); // 100ms, 200ms, 400ms...
        await Future.delayed(Duration(milliseconds: delayMs));
      }
    }

    // All retries exhausted
    _log.severe('❌ $operationName failed after ${maxRetries + 1} attempts');
    throw lastException ??
        Exception('$operationName failed after ${maxRetries + 1} attempts');
  }

  /// Verify device connection state
  ///
  /// Returns true if device is connected and ready for operations
  static Future<bool> isDeviceReady(BrilliantDevice device) async {
    try {
      final connectionState = await device.connectionState.first.timeout(
        const Duration(seconds: 3),
      );
      return connectionState.state == BrilliantConnectionState.connected;
    } catch (e) {
      _log.warning('Cannot verify device connection: $e');
      return false;
    }
  }

  /// Categorize error for logging/debugging
  ///
  /// Returns human-readable error category
  static String categorizeError(dynamic error) {
    if (error is TimeoutException) {
      return 'TIMEOUT';
    } else if (error is StateError) {
      return 'STATE_ERROR';
    } else if (error.toString().contains('disconnected')) {
      return 'DISCONNECTED';
    } else if (error.toString().contains('GATT')) {
      return 'GATT_ERROR';
    } else {
      return 'UNKNOWN';
    }
  }
}
