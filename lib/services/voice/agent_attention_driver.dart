import 'dart:async';

import 'package:noa/services/voice/agent_attention_sync.dart';

/// Sends one `set_attention` RPC. Returns the raw body, or a transport
/// failure string (see [AgentAttentionDriver.isFailure]).
typedef AttentionSendFn = Future<String> Function(
  AgentAttentionState state, {
  required bool speakOnFailure,
});

/// Outcome of [AgentAttentionDriver.ensure].
enum AttentionEnsureResult {
  /// Agent confirmed the requested state.
  acked,

  /// A newer request for a different state replaced this one.
  superseded,

  /// Transport never became ready within the wait budget.
  transportUnavailable,

  /// All attempts failed (timeout / RPC error).
  failed,
}

/// Drives `set_attention`: one RPC per real change, latest wins, server ack
/// is source of truth. Coalesces concurrent callers; ignores stale acks;
/// bounded retries; [invalidate] drops ack (keeps desired) across reconnect;
/// repeated server disagreement stops the loop (no ping-pong).
final class AgentAttentionDriver {
  AgentAttentionDriver({
    required AttentionSendFn send,
    required bool Function() isTransportReady,
    this.maxAttempts = 3,
    this.retryBaseDelay = const Duration(milliseconds: 250),
    this.transportPollInterval = const Duration(milliseconds: 100),
    Future<void> Function(Duration duration)? sleep,
    void Function(String message)? log,
  }) : _send = send,
       _isTransportReady = isTransportReady,
       _sleep = sleep ?? _defaultSleep,
       _log = log ?? _noopLog;

  final AttentionSendFn _send;
  final bool Function() _isTransportReady;
  final Future<void> Function(Duration duration) _sleep;
  final void Function(String message) _log;

  /// Attempts per desired state before reporting failure.
  final int maxAttempts;

  /// First retry waits this long; later retries scale linearly.
  final Duration retryBaseDelay;

  /// Poll cadence while [ensure] waits for the transport.
  final Duration transportPollInterval;

  /// Server disagreements tolerated before the loop stops (no ping-pong).
  static const int maxServerDisagreements = 2;

  final AgentAttentionSync _sync = AgentAttentionSync();
  Future<String>? _drain;
  bool _speakOnFailure = true;

  /// Last state the agent confirmed (null after [invalidate]).
  AgentAttentionState? get acked => _sync.acked;

  /// Latest state requested locally.
  AgentAttentionState? get desired => _sync.desired;

  /// True while a drain is sending.
  bool get inFlight => _drain != null;

  static bool isFailure(String result) =>
      result.startsWith('[RPC]') || result.startsWith('RPC Error');

  static Future<void> _defaultSleep(Duration duration) =>
      Future<void>.delayed(duration);

  static void _noopLog(String _) {}

  /// Requests [state]. Resolves with the ack body for the *final* acked state
  /// (or a failure string). Skips the RPC when already acked.
  Future<String> request(
    AgentAttentionState state, {
    bool speakOnFailure = true,
  }) {
    _sync.setDesired(state);
    _speakOnFailure = speakOnFailure;
    final inFlight = _drain;
    if (inFlight != null) {
      return inFlight;
    }
    if (!_sync.needsRpc(state)) {
      _log('set_attention(${state.value}) skipped — already acked');
      return Future<String>.value(AgentAttentionSync.ackPayload(state));
    }
    return _drain = _runDrain();
  }

  /// Drops the ack so the next [request] is sent again. Keeps [desired] so a
  /// reconnect can resend the intended state.
  void invalidate() {
    _sync.invalidate();
  }

  /// Sends [state] again although it may be acked, because what goes with it
  /// changed. A different state requested meanwhile wins and nothing is sent.
  Future<String> resend(AgentAttentionState state) async {
    while (_drain != null) {
      await _drain;
    }
    final desired = _sync.desired;
    if (desired != null && desired != state) {
      return AgentAttentionSync.ackPayload(desired);
    }
    invalidate();
    return request(state, speakOnFailure: false);
  }

  /// Waits until the agent has acked [state] (or the request fails).
  ///
  /// If the transport is down, waits up to [transportWait] for it to come
  /// back before sending — covers the reconnect window where a text send
  /// would otherwise be dropped.
  Future<AttentionEnsureResult> ensure(
    AgentAttentionState state, {
    bool speakOnFailure = true,
    Duration transportWait = const Duration(seconds: 3),
  }) async {
    if (!await _awaitTransport(transportWait)) {
      _sync.setDesired(state);
      return AttentionEnsureResult.transportUnavailable;
    }
    final result = await request(state, speakOnFailure: speakOnFailure);
    if (_sync.acked == state) {
      return AttentionEnsureResult.acked;
    }
    if (_sync.desired != state) {
      return AttentionEnsureResult.superseded;
    }
    if (isFailure(result)) {
      return AttentionEnsureResult.failed;
    }
    // Drain finished for an older desired state — run once more for ours.
    final retry = await request(state, speakOnFailure: speakOnFailure);
    if (_sync.acked == state) {
      return AttentionEnsureResult.acked;
    }
    if (_sync.desired != state) {
      return AttentionEnsureResult.superseded;
    }
    return isFailure(retry)
        ? AttentionEnsureResult.failed
        : AttentionEnsureResult.superseded;
  }

  Future<bool> _awaitTransport(Duration budget) async {
    if (_isTransportReady()) {
      return true;
    }
    final deadline = DateTime.now().add(budget);
    while (DateTime.now().isBefore(deadline)) {
      await _sleep(transportPollInterval);
      if (_isTransportReady()) {
        return true;
      }
    }
    return _isTransportReady();
  }

  Future<String> _runDrain() async {
    try {
      return await _drainLoop();
    } finally {
      // Runs synchronously after the loop returns; no awaits in between, so
      // no request() can observe a stale in-flight future.
      _drain = null;
    }
  }

  /// Sends until `desired == acked`, retrying transient failures. Re-reads
  /// [AgentAttentionSync.desired] every iteration so a state change during an
  /// in-flight RPC is picked up without a second drain.
  Future<String> _drainLoop() async {
    var attempts = 0;
    var disagreements = 0;
    AgentAttentionState? attemptTarget;
    String last = '';

    while (true) {
      final target = _sync.desired;
      if (target == null || !_sync.needsRpc(target)) {
        break;
      }
      if (attemptTarget != target) {
        attemptTarget = target;
        attempts = 0;
      }
      attempts += 1;

      final seq = _sync.beginSend();
      final speak = _speakOnFailure && attempts >= maxAttempts;
      last = await _send(target, speakOnFailure: speak);

      if (_sync.desired != target) {
        // Superseded mid-flight — result belongs to an older intent.
        if (!isFailure(last)) {
          _sync.applySuccess(seq: seq, requested: target, rawResult: last);
        }
        continue;
      }

      if (isFailure(last)) {
        if (attempts >= maxAttempts) {
          _log(
            'set_attention(${target.value}) failed after $attempts attempts: '
            '$last',
          );
          return last;
        }
        await _sleep(retryBaseDelay * attempts);
        continue;
      }

      _sync.applySuccess(seq: seq, requested: target, rawResult: last);
      final acked = _sync.acked;
      if (acked != null && acked != target) {
        disagreements += 1;
        _log(
          'set_attention(${target.value}) answered ${acked.value} '
          '(disagreement $disagreements/$maxServerDisagreements)',
        );
        if (disagreements >= maxServerDisagreements) {
          return AgentAttentionSync.ackPayload(acked);
        }
        // Loop re-sends: desired still != acked.
        continue;
      }
      disagreements = 0;
    }

    final acked = _sync.acked;
    if (acked != null) {
      return AgentAttentionSync.ackPayload(acked);
    }
    return last;
  }
}
