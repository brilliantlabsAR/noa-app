import 'dart:async';

import 'package:logging/logging.dart';

final _log = Logger('DisplayCommandQueue');

/// Strict FIFO queue for Halo display transactions.
///
/// Every logical display operation (layout, sprites, wave) must run through
/// [enqueue] so BLE steps from different callers never interleave.
class DisplayCommandQueue {
  Future<void> _chain = Future.value();
  int _depth = 0;
  Completer<void>? _idleCompleter;

  /// Number of operations waiting or in flight (including current).
  int get depth => _depth;

  /// Whether the queue has pending work beyond the active transaction.
  bool get hasPendingWork => _depth > 0;

  void _signalIdleIfNeeded() {
    if (_depth > 0) {
      return;
    }
    final completer = _idleCompleter;
    _idleCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  /// Blocks until all enqueued transactions finish or [timeout] elapses.
  ///
  /// Returns `true` when idle, `false` on timeout (depth may still be > 0).
  Future<bool> waitUntilIdle({
    Duration timeout = const Duration(minutes: 2),
    Duration pollInterval = const Duration(milliseconds: 50),
  }) async {
    if (_depth == 0) {
      return true;
    }
    final completer = _idleCompleter ??= Completer<void>();
    try {
      await completer.future.timeout(timeout);
      return _depth == 0;
    } on TimeoutException {
      _log.warning('[DisplayQueue] waitUntilIdle timeout depth=$_depth');
      return false;
    }
  }

  /// Enqueues [operation] after all prior transactions complete.
  Future<T> enqueue<T>(String label, Future<T> Function() operation) {
    _depth++;
    final sw = Stopwatch()..start();
    _log.fine('[DisplayQueue] START $label depth=$_depth');

    final result = _chain.then((_) async {
      try {
        return await operation();
      } finally {
        sw.stop();
        _log.fine(
          '[DisplayQueue] END $label ${sw.elapsedMilliseconds}ms depth=$_depth',
        );
      }
    });

    _chain = result.then((_) => null, onError: (_) => null);
    result.whenComplete(() {
      if (_depth > 0) {
        _depth--;
      }
      _signalIdleIfNeeded();
    });

    return result;
  }

  /// Fire-and-forget enqueue — for sync callers (e.g. overlay listeners).
  void enqueueUnawaited(String label, Future<void> Function() operation) {
    enqueue(label, operation).catchError((Object e, StackTrace st) {
      _log.warning('[DisplayQueue] $label failed: $e', e, st);
    });
  }
}
