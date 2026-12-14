import 'dart:convert';

/// The attention state sent to the agent via `set_attention`.
enum AgentAttentionState {
  /// Mic is open and the agent is in STT/idle mode.
  capturing('capturing'),

  /// The user spoke and the agent is generating / TTS is playing.
  conversing('conversing');

  /// The wire value sent over RPC.
  final String value;
  const AgentAttentionState(this.value);

  static AgentAttentionState? fromValue(String value) {
    for (final state in AgentAttentionState.values) {
      if (state.value == value) {
        return state;
      }
    }
    return null;
  }
}

/// Tracks `set_attention` desire vs ack. Invalidate on reconnect so the next
/// send is not skipped.
final class AgentAttentionSync {
  AgentAttentionState? _acked;
  AgentAttentionState? _desired;
  int _seq = 0;
  int _appliedSeq = 0;

  /// Last state the agent confirmed (null after disconnect / before first ack).
  AgentAttentionState? get acked => _acked;

  /// Desired state (may differ from [acked] while RPC is in flight).
  AgentAttentionState? get desired => _desired;

  /// True when [state] is not the last confirmed agent state.
  bool needsRpc(AgentAttentionState state) => _acked != state;

  void setDesired(AgentAttentionState state) {
    _desired = state;
  }

  /// Drop the ack so the next [needsRpc] is true across a flap / rejoin.
  /// Keeps [desired] so reconnect can resend the intended state.
  void invalidate() {
    _acked = null;
    _appliedSeq = 0;
  }

  int beginSend() {
    _seq += 1;
    return _seq;
  }

  /// Apply success; ignore stale/out-of-order responses.
  bool applySuccess({
    required int seq,
    required AgentAttentionState requested,
    required String rawResult,
  }) {
    if (seq < _appliedSeq) {
      return false;
    }
    _appliedSeq = seq;
    _acked = parseState(rawResult) ?? requested;
    return true;
  }

  /// Wire body after `set_attention`. Failures return null.
  static AgentAttentionState? parseState(String rawResult) {
    if (rawResult.startsWith('[RPC]') || rawResult.startsWith('RPC Error')) {
      return null;
    }
    try {
      final decoded = jsonDecode(rawResult);
      if (decoded is Map) {
        final value = decoded['state'];
        if (value is String) {
          return AgentAttentionState.fromValue(value);
        }
      }
    } catch (_) {}
    for (final state in AgentAttentionState.values) {
      if (rawResult.contains('"state":"${state.value}"') ||
          rawResult.contains('"state": "${state.value}"')) {
        return state;
      }
    }
    return null;
  }

  static String ackPayload(AgentAttentionState state) {
    return '{"state":"${state.value}"}';
  }
}
