import 'dart:async';

import 'package:logging/logging.dart';

final Logger _log = Logger('QlipCallTrace');

/// Tick of the event-loop probe that runs while a traced call is pending.
const Duration _probeInterval = Duration(milliseconds: 250);

/// A loop gap at or above this is logged as a warning (a freeze, not jitter).
const int _freezeWarnMs = 1000;

int _startModelInFlight = 0;

/// Native `startModel` calls currently pending (registry, scene gate, notes).
/// Two starts at once compile on the same main thread — the 15 s Dart freeze
/// that drops LiveKit — so optional loads wait for this to reach zero.
int get qlipStartModelInFlight => _startModelInFlight;

/// Logs `[QLIP_CALL]` before and after a native qlip call.
///
/// On iOS Dart runs on the main thread, and the qlip plugin runs some SDK
/// calls synchronously there — while one of those is stuck, no Dart timer
/// fires (LiveKit ping, BLE timeouts). The `maxLoopGap` in the "after" line
/// is the longest gap between [_probeInterval] ticks while the call was
/// pending: ~250 ms means the loop stayed live; seconds means it froze.
Future<T> traceQlipCall<T>(
  String method,
  String modelName,
  Future<T> Function() call,
) async {
  final watch = Stopwatch()..start();
  var lastTickMs = 0;
  var maxGapMs = 0;
  final probe = Timer.periodic(_probeInterval, (_) {
    final nowMs = watch.elapsedMilliseconds;
    if (nowMs - lastTickMs > maxGapMs) {
      maxGapMs = nowMs - lastTickMs;
    }
    lastTickMs = nowMs;
  });
  _log.info('[QLIP_CALL] → $method($modelName)');
  final isStart = method == 'startModel';
  if (isStart) {
    _startModelInFlight += 1;
  }
  var outcome = 'ok';
  try {
    return await call();
  } catch (e) {
    outcome = 'error: $e';
    rethrow;
  } finally {
    if (isStart) {
      _startModelInFlight -= 1;
    }
    probe.cancel();
    final totalMs = watch.elapsedMilliseconds;
    // A freeze that ends with the call completing never reaches a tick.
    if (totalMs - lastTickMs > maxGapMs) {
      maxGapMs = totalMs - lastTickMs;
    }
    final line =
        '[QLIP_CALL] ← $method($modelName) $outcome in ${totalMs}ms '
        'maxLoopGap=${maxGapMs}ms';
    if (maxGapMs >= _freezeWarnMs) {
      _log.warning('$line — Dart event loop FROZE during this call');
    } else {
      _log.info(line);
    }
  }
}
