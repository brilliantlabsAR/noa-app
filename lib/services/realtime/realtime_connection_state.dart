enum RealtimeConnectionPhase {
  disconnected,
  connecting,
  connected,
  reconnecting,
}

class RealtimeConnectionState {
  final RealtimeConnectionPhase phase;
  final String? userId;
  final int reconnectAttempt;
  final String? lastError;

  const RealtimeConnectionState({
    this.phase = RealtimeConnectionPhase.disconnected,
    this.userId,
    this.reconnectAttempt = 0,
    this.lastError,
  });

  bool get isConnected => phase == RealtimeConnectionPhase.connected;

  RealtimeConnectionState copyWith({
    RealtimeConnectionPhase? phase,
    String? userId,
    int? reconnectAttempt,
    String? lastError,
    bool clearError = false,
  }) {
    return RealtimeConnectionState(
      phase: phase ?? this.phase,
      userId: userId ?? this.userId,
      reconnectAttempt: reconnectAttempt ?? this.reconnectAttempt,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}
