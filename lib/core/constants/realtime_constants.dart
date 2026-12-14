/// WebSocket realtime gateway settings (matches noaapi `config/websocket.py`).
abstract final class RealtimeConstants {
  static const realtimePath = '/ws/realtime/';

  /// Close code after any auth event, or when a connect is rejected before
  /// an event can be sent. Not by itself a new login or suspension.
  static const authCloseCode = 4401;

  /// Foreground ping, so a dead socket is found within ~20 s. The server only
  /// answers "pong" (presence is refreshed by its own 25 s loop, TTL 75 s).
  static const heartbeatInterval = Duration(seconds: 10);

  /// Slower ping while backgrounded with Halo linked (under presence TTL).
  static const backgroundHeartbeatInterval = Duration(seconds: 35);

  static const pongTimeout = Duration(seconds: 10);

  /// Tear down and reconnect when `connection.ready` never arrives.
  static const connectTimeout = Duration(seconds: 15);

  static const initialReconnectDelay = Duration(seconds: 1);
  static const maxReconnectDelay = Duration(seconds: 30);
  static const maxReconnectAttempts = 12;

  /// Backgrounded, a socket must stay up this long before its drop counts as
  /// a fresh start. A socket that dies every minute while the phone is locked
  /// then backs off instead of reconnecting after 1 s forever.
  static const backgroundStableSocket = Duration(minutes: 5);

  /// Outbound messages queued while socket is down.
  static const maxOutboundQueueSize = 50;

  /// Reconnect when last pong is older than this after resume. Uses the
  /// background interval: that is the ping rate just before a resume, so a
  /// healthy socket is never torn down for being "stale".
  static Duration get staleConnectionThreshold =>
      backgroundHeartbeatInterval + pongTimeout;
}
