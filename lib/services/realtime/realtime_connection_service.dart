import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:brilliant_ble/brilliant_device.dart';
import 'package:noa/core/api/interceptors/app_build_interceptor.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/core/constants/realtime_constants.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';
import 'package:noa/services/realtime/game_realtime_query_service.dart';
import 'package:noa/services/realtime/realtime_connection_state.dart';
import 'package:noa/services/realtime/realtime_ws_url.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

part 'realtime_connection_service.g.dart';

final _log = Logger('RealtimeConnectionService');

/// WebSocket session for app-message delivery.
///
/// [RealtimeConnectionState] is exposed for diagnostics only — UI should not
/// watch it unless a connection indicator is added deliberately.
@Riverpod(keepAlive: true)
class RealtimeConnectionService extends _$RealtimeConnectionService {
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _socketSub;
  StreamSubscription<ConnectivityState>? _connectivitySub;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  Timer? _pongWatchdog;
  Timer? _connectTimeout;

  int _reconnectAttempt = 0;

  /// Access token the open socket connected with. The server keeps this
  /// token for the socket's lifetime; an HTTP refresh does not update it.
  String? _socketToken;

  /// One forced refresh per run of 4401 closes, reset on `connection.ready`,
  /// so a rejected token cannot loop refreshes.
  bool _authRefreshTried = false;
  bool _manualDisconnect = false;
  bool _reconnectScheduled = false;
  bool _heartbeatInBackground = false;
  bool _isBackgrounded = false;
  DateTime? _lastPongAt;

  /// When the open socket got `connection.ready` (its lifetime in logs and
  /// the background backoff rule).
  DateTime? _readyAt;
  final List<String> _outboundQueue = [];

  /// False while backgrounded without Halo: the socket is not kept, push
  /// covers events and resume reconnects.
  bool get _keepsSocket => !_isBackgrounded || _heartbeatInBackground;

  @override
  RealtimeConnectionState build() {
    ref.onDispose(_teardown);
    return const RealtimeConnectionState();
  }

  /// Connect when logged in; no-op if already connected or connecting.
  Future<void> ensureConnected() async {
    if (_manualDisconnect) {
      return;
    }
    // Recover from a half-dead session: phase still says connected but the
    // channel was closed (e.g. stale resume closed the socket without
    // downgrading phase). Without this, sends queue forever and reconnect
    // never runs because [ensureConnected] treats "connected" as healthy.
    if (state.phase == RealtimeConnectionPhase.connected && _channel == null) {
      _log.warning(
        'WebSocket phase=connected but channel is null — reconnecting',
      );
      await _connect();
      return;
    }
    if (state.phase == RealtimeConnectionPhase.connected ||
        state.phase == RealtimeConnectionPhase.connecting) {
      return;
    }
    await _connect();
  }

  /// The player asked to reconnect (offline banner): start over with a
  /// fresh socket and a fresh retry budget, even if a connect attempt is
  /// still waiting for `connection.ready`.
  Future<void> reconnectNow() async {
    if (_manualDisconnect) {
      return;
    }
    _resetBackoff();
    if (state.phase == RealtimeConnectionPhase.connected && _channel != null) {
      return;
    }
    _log.info('WebSocket reconnect requested (${state.phase.name})');
    await _connect();
  }

  /// Disconnect on logout — clears queue and stops reconnect loops.
  Future<void> disconnect() async {
    _manualDisconnect = true;
    _resetBackoff();
    await _closeSocket();
    _setPhase(RealtimeConnectionPhase.disconnected);
  }

  /// Re-enable connection after login.
  void resetForLogin() {
    _manualDisconnect = false;
    _reconnectAttempt = 0;
    _heartbeatInBackground = false;
  }

  /// Background policy:
  /// - Halo BLE connected: keep heartbeat (justified by bluetooth-central /
  ///   audio background modes already declared for glasses).
  /// - Otherwise: pause heartbeat; reconnect on resume / FCM.
  void handleAppLifecycleState(AppLifecycleState lifecycle) {
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        _onAppResumed();
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _onAppBackgrounded();
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  /// True when a Halo glasses session is linked (including standby/sleeping).
  bool _isHaloBleLinked() {
    final device = ref.read(bluetoothControllerProvider).connectedDevice;
    return device != null && device.type == BrilliantDeviceType.halo;
  }

  /// Re-applies the background heartbeat policy when Halo connects or
  /// disconnects while the app is already backgrounded (called by
  /// BackgroundSessionCoordinator).
  void reevaluateBackgroundPolicy() {
    if (!_isBackgrounded || _manualDisconnect) {
      return;
    }
    _onAppBackgrounded();
  }

  void _onAppBackgrounded() {
    _isBackgrounded = true;
    if (_manualDisconnect) {
      return;
    }

    // Safer App Review posture: only keep the socket warm with Halo linked.
    if (!_isHaloBleLinked()) {
      _heartbeatInBackground = false;
      _pauseHeartbeat();
      _log.info('WebSocket background — heartbeat paused (no Halo BLE link)');
      return;
    }

    _heartbeatInBackground = true;
    if (state.phase == RealtimeConnectionPhase.connected && _channel != null) {
      _startHeartbeat();
      _sendPing();
      _armPongWatchdog();
      _log.info(
        'WebSocket keep-alive in background (Halo linked, heartbeat continues)',
      );
    } else if (state.phase != RealtimeConnectionPhase.connecting) {
      unawaited(ensureConnected());
    }
  }

  void _pauseHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _resetPongWatchdog();
  }

  void _onAppResumed() {
    _isBackgrounded = false;
    _heartbeatInBackground = false;
    if (_manualDisconnect) {
      return;
    }
    // External trigger — restart the backoff loop instead of inheriting a
    // spent attempt counter from before background.
    _resetBackoff();

    if (state.phase == RealtimeConnectionPhase.connected) {
      final lastPong = _lastPongAt;
      final stale =
          lastPong == null ||
          DateTime.now().difference(lastPong) >
              RealtimeConstants.staleConnectionThreshold;
      if (stale) {
        // Must downgrade phase before closing — otherwise ensureConnected()
        // sees phase=connected and no-ops while _channel is already null.
        _log.info('WebSocket stale after background — reconnecting');
        _setPhase(
          RealtimeConnectionPhase.reconnecting,
          lastError: 'stale_after_background',
        );
        unawaited(_closeSocket());
        unawaited(_connect());
        return;
      }
      if (_channel == null) {
        _log.warning(
          'WebSocket resumed connected with null channel — reconnecting',
        );
        _setPhase(RealtimeConnectionPhase.reconnecting);
        unawaited(_connect());
        return;
      }
      _startHeartbeat();
      _sendPing();
      _armPongWatchdog();
      return;
    }

    if (state.phase != RealtimeConnectionPhase.connecting) {
      unawaited(ensureConnected());
    }
  }

  /// Heartbeat is paused while backgrounded without Halo; the sink may be
  /// half-open and `sink.add` would succeed without delivering.
  bool get _heartbeatPaused => _isBackgrounded && !_heartbeatInBackground;

  /// True when a frame written now is expected to reach the server.
  bool get isSendReady {
    return state.phase == RealtimeConnectionPhase.connected &&
        _channel != null &&
        !_heartbeatPaused;
  }

  /// Send a JSON object. Returns true when written to a live socket; false
  /// when queued for the next `connection.ready`.
  bool sendJson(Map<String, dynamic> payload) {
    final encoded = jsonEncode(payload);
    if (kDebugMode) {
      _log.info('WS → ${_summarizeFrame(payload)}');
    }
    if (isSendReady) {
      try {
        _channel!.sink.add(encoded);
        return true;
      } catch (e, st) {
        _log.warning('WebSocket send failed', e, st);
        _enqueueOutbound(encoded);
        unawaited(_scheduleReconnect());
        return false;
      }
    }
    if (kDebugMode) {
      _log.info(
        'WS → queued (${_heartbeatPaused ? 'heartbeat paused' : 'socket not ready'})',
      );
    }
    _enqueueOutbound(encoded);
    unawaited(ensureConnected());
    return false;
  }

  /// Sends [payload] only if the socket can take it right now. Unlike
  /// [sendJson] it never queues: false means the caller should use its own
  /// fallback at once (map requests go over HTTP) instead of waiting for a
  /// reconnect, and the frame is not also sent after it, so the server does
  /// not do the work twice. A failed write still starts a reconnect.
  bool sendJsonNow(Map<String, dynamic> payload) {
    if (!isSendReady) {
      return false;
    }
    try {
      _channel!.sink.add(jsonEncode(payload));
      if (kDebugMode) {
        _log.info('WS → ${_summarizeFrame(payload)}');
      }
      return true;
    } catch (e, st) {
      _log.warning('WebSocket send failed — caller falls back', e, st);
      unawaited(_scheduleReconnect());
      return false;
    }
  }

  Future<void> _connect() async {
    if (_manualDisconnect) {
      return;
    }

    _cancelReconnectTimer();
    _setPhase(
      RealtimeConnectionPhase.connecting,
      reconnectAttempt: _reconnectAttempt,
      clearError: true,
    );

    final refresher = ref.read(accessTokenRefresherProvider);
    final token = await refresher.ensureFreshAccessToken();
    if (token == null || token.isEmpty) {
      _log.fine('Skipping WebSocket connect — no access token');
      _setPhase(
        RealtimeConnectionPhase.disconnected,
        lastError: 'missing_token',
      );
      return;
    }

    await _closeSocket();

    try {
      _socketToken = token;
      final uri = buildRealtimeWebSocketUri();
      final appBuildHeaders = await AppBuildInterceptor.headers();
      _log.info(
        'Connecting WebSocket ${uri.scheme}://${uri.host} '
        'build=${appBuildHeaders[AppBuildInterceptor.buildHeader]}',
      );
      final WebSocketChannel channel = IOWebSocketChannel.connect(
        uri,
        headers: realtimeWebSocketHeaders(
          token,
          appBuildHeaders: appBuildHeaders,
        ),
      );
      _channel = channel;
      _socketSub = channel.stream.listen(
        _onSocketData,
        onError: _onSocketError,
        onDone: _onSocketDone,
        cancelOnError: false,
      );

      _watchConnectivity();
      if (_keepsSocket) {
        _startHeartbeat();
      }
      _armConnectTimeout();
    } catch (e, st) {
      _log.warning('WebSocket connect failed', e, st);
      _setPhase(RealtimeConnectionPhase.reconnecting, lastError: e.toString());
      unawaited(_scheduleReconnect());
    }
  }

  void _onSocketData(dynamic data) {
    final frameText = data?.toString() ?? '';
    if (frameText.isEmpty) {
      return;
    }

    if (frameText == RealtimeControlTypes.plainPong ||
        frameText.trim() == RealtimeControlTypes.plainPong) {
      _recordPong();
      return;
    }

    Map<String, dynamic>? json;
    try {
      final decoded = jsonDecode(frameText);
      if (decoded is Map) {
        json = decoded.cast<String, dynamic>();
      }
    } catch (_) {
      if (kDebugMode) {
        _log.info(
          'WS ← non-JSON frame (${frameText.length} chars): '
          '${_truncate(frameText)}',
        );
      }
      return;
    }

    if (json == null) {
      if (kDebugMode) {
        _log.info('WS ← non-object JSON frame');
      }
      return;
    }

    final type = json[RealtimePayloadKeys.type] as String?;
    if (type == RealtimeControlTypes.connectionReady) {
      _cancelConnectTimeout();
      _readyAt = DateTime.now();
      // Backgrounded, a reconnect only counts as recovered once the socket
      // has stayed up (see [_onSocketDone]); resume resets the backoff.
      if (!_isBackgrounded) {
        _reconnectAttempt = 0;
      }
      _authRefreshTried = false;
      final userId = json[RealtimePayloadKeys.userId]?.toString();
      _setPhase(
        RealtimeConnectionPhase.connected,
        userId: userId,
        reconnectAttempt: 0,
        clearError: true,
      );
      _flushOutboundQueue();
      _recordPong();
      _log.info('WS ← connection.ready userId=$userId');
      return;
    }

    if (type == 'auth.session.replaced') {
      // The server ended this login (another device signed in, or the
      // account was suspended); it closes the socket with 4401 next.
      final suspended = json['errorCode'] == 'account_suspended';
      _log.warning('WS ← auth.session.replaced suspended=$suspended');
      // The 4401 that follows must not trigger a refresh-and-reconnect.
      _authRefreshTried = true;
      ref
          .read(accessTokenRefresherProvider)
          .expireSession(suspended: suspended);
      return;
    }

    if (type == 'auth.session.invalid') {
      // Credentials are no longer usable (blacklisted token, inactive or
      // deleted user): sign out without the "another device" message.
      _log.warning('WS ← auth.session.invalid errorCode=${json['errorCode']}');
      _authRefreshTried = true;
      ref.read(accessTokenRefresherProvider).rejectCredentials();
      return;
    }

    if (type == 'auth.token.expired') {
      // Only this socket's access token ran out; the login is still good.
      _log.info('WS ← auth.token.expired — refreshing and reconnecting');
      _authRefreshTried = true;
      unawaited(_reconnectWithFreshToken());
      return;
    }

    if (type == 'connection.error') {
      // `authentication_unavailable`: a transient server-side check failure.
      // Keep the login; the 1011 close that follows reconnects with backoff.
      _log.warning('WS ← connection.error errorCode=${json['errorCode']}');
      return;
    }

    if (type == RealtimeControlTypes.pong) {
      _recordPong();
      return;
    }

    if (type == RealtimeAppMessageTypes.quotaUpdated) {
      ref
          .read(quotaNotifierProvider.notifier)
          .applyServerQuota(json, source: 'ws');
      return;
    }

    if (isRealtimeControlMessageType(type)) {
      // Game/genesis async job failures reuse type=error with category set —
      // route them like FCM, do not swallow as protocol control.
      if (!isRoutableAsyncJobErrorEnvelope(json)) {
        if (type == RealtimeAckTypes.gameEventFailed ||
            type == RealtimeAckTypes.userMapError) {
          _log.warning('WS ← ${_summarizeFrame(json)}');
          ref
              .read(gameRealtimeQueryServiceProvider)
              .tryDeliverRaw(type: type, flat: json);
        } else {
          if (kDebugMode) {
            _log.info('WS ← control ${_summarizeFrame(json)}');
          }
        }
        return;
      }
    }

    if (kDebugMode) {
      _log.info('WS ← ${_summarizeFrame(json)}');
    }

    final message = AppMessageParser.parseFromWebSocket(json);
    if (message == null) {
      _log.warning(
        'WS ← unparsed app frame type=$type keys=${json.keys.toList()}',
      );
      return;
    }

    unawaited(ref.read(appMessageRouterProvider).route(message));
  }

  void _onSocketError(Object error) {
    _log.warning('WS disconnected (error): $error');
    _setPhase(
      RealtimeConnectionPhase.reconnecting,
      lastError: error.toString(),
    );
    unawaited(_scheduleReconnect());
  }

  void _onSocketDone() {
    if (_manualDisconnect) {
      _log.info('WS closed (manual disconnect)');
      return;
    }
    // A 4401 with no auth event first means the connect itself was
    // rejected, usually an expired token: refresh once over HTTP before
    // retrying. Only a refresh the server rejects signs the user out.
    if (_channel?.closeCode == RealtimeConstants.authCloseCode &&
        !_authRefreshTried) {
      _authRefreshTried = true;
      _log.warning('WS closed 4401 — refreshing token once, then reconnect');
      unawaited(_reconnectWithFreshToken());
      return;
    }
    final now = DateTime.now();
    final readyAt = _readyAt;
    final lastPong = _lastPongAt;
    final lifetime = readyAt == null ? null : now.difference(readyAt);
    if (_isBackgrounded &&
        lifetime != null &&
        lifetime >= RealtimeConstants.backgroundStableSocket) {
      _reconnectAttempt = 0;
    }
    _readyAt = null;
    _log.warning(
      'WS disconnected (socket closed) — scheduling reconnect '
      'attempt=$_reconnectAttempt code=${_channel?.closeCode} '
      'reason=${_channel?.closeReason ?? ""} '
      'background=$_isBackgrounded '
      'lifetime=${lifetime == null ? '-' : '${lifetime.inSeconds}s'} '
      'lastPong=${lastPong == null ? '-' : '${now.difference(lastPong).inSeconds}s ago'}',
    );
    _setPhase(RealtimeConnectionPhase.reconnecting);
    unawaited(_scheduleReconnect());
  }

  /// Compact frame summary for logcat (avoids dumping full placement arrays).
  static String _summarizeFrame(Map<String, dynamic> json) {
    final type =
        json[RealtimePayloadKeys.type] ??
        json[RealtimePayloadKeys.event] ??
        '?';
    final category = json[RealtimePayloadKeys.category];
    final requestId =
        json[RealtimePayloadKeys.clientRequestId] ?? json['client_request_id'];
    final mapMode = json[RealtimePayloadKeys.map];
    final nested = json[RealtimePayloadKeys.data];
    Map<String, dynamic>? data;
    if (nested is Map) {
      data = nested.cast<String, dynamic>();
    }

    final effectiveType = data != null
        ? (data[RealtimePayloadKeys.type] ??
              data[RealtimePayloadKeys.event] ??
              type)
        : type;
    final effectiveRequestId =
        requestId ??
        data?[RealtimePayloadKeys.clientRequestId] ??
        data?['client_request_id'];
    final effectiveMap = mapMode ?? data?[RealtimePayloadKeys.map];

    final users = _listLen(json['users'] ?? data?['users']);
    final placements = _listLen(json['placements'] ?? data?['placements']);
    final clusters = _listLen(json['clusters'] ?? data?['clusters']);
    final complete = json['complete'] ?? data?['complete'];
    final batchIndex = json['batchIndex'] ?? data?['batchIndex'];
    final batchCount = json['batchCount'] ?? data?['batchCount'];

    final parts = <String>[
      'type=$effectiveType',
      if (category != null) 'category=$category',
      if (effectiveMap != null) 'map=$effectiveMap',
      if (effectiveRequestId != null) 'id=$effectiveRequestId',
      if (users != null) 'users=$users',
      if (placements != null) 'placements=$placements',
      if (clusters != null) 'clusters=$clusters',
      if (batchIndex != null)
        'batch=$batchIndex${batchCount != null ? '/$batchCount' : ''}',
      if (complete != null) 'complete=$complete',
    ];
    return parts.join(' ');
  }

  static int? _listLen(dynamic value) {
    if (value is List) {
      return value.length;
    }
    return null;
  }

  static String _truncate(String value, [int max = 160]) {
    final trimmed = value.replaceAll('\n', ' ').trim();
    if (trimmed.length <= max) {
      return trimmed;
    }
    return '${trimmed.substring(0, max)}…';
  }

  void _watchConnectivity() {
    if (_connectivitySub != null) {
      return;
    }
    final connectivity = ref.read(connectivityMonitoringServiceProvider);
    _connectivitySub = connectivity.stateStream.listen((snapshot) {
      if (_manualDisconnect) {
        return;
      }
      if (snapshot.isConnected &&
          state.phase != RealtimeConnectionPhase.connected) {
        if (!_keepsSocket) {
          return;
        }
        // Backgrounded, a network flap must not wipe the backoff.
        if (!_isBackgrounded) {
          _resetBackoff();
        }
        unawaited(ensureConnected());
      }
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    final interval = _heartbeatInBackground
        ? RealtimeConstants.backgroundHeartbeatInterval
        : RealtimeConstants.heartbeatInterval;
    _heartbeatTimer = Timer.periodic(interval, (_) {
      if (state.phase != RealtimeConnectionPhase.connected) {
        return;
      }
      _sendPing();
      _armPongWatchdog();
    });
  }

  void _sendPing() {
    if (_channel == null) {
      return;
    }
    try {
      _channel!.sink.add(
        jsonEncode({RealtimePayloadKeys.type: RealtimeControlTypes.ping}),
      );
    } catch (e, st) {
      _log.warning('WebSocket ping failed', e, st);
      unawaited(_scheduleReconnect());
    }
  }

  void _armPongWatchdog() {
    // A ping is still unanswered: keep its deadline. Re-arming on every ping
    // would push it back forever once pongTimeout >= the ping interval.
    if (_pongWatchdog?.isActive ?? false) {
      return;
    }
    _pongWatchdog = Timer(RealtimeConstants.pongTimeout, () {
      _log.warning('WebSocket pong timeout — reconnecting');
      // Downgrade phase before close so sendJson/ensureConnected cannot treat
      // a null channel as a healthy connected session.
      _setPhase(
        RealtimeConnectionPhase.reconnecting,
        lastError: 'pong_timeout',
      );
      unawaited(_closeSocket());
      unawaited(_scheduleReconnect());
    });
  }

  void _armConnectTimeout() {
    _cancelConnectTimeout();
    _connectTimeout = Timer(RealtimeConstants.connectTimeout, () {
      _connectTimeout = null;
      if (state.phase != RealtimeConnectionPhase.connecting) {
        return;
      }
      _log.warning('WebSocket connect timeout — no connection.ready');
      _setPhase(
        RealtimeConnectionPhase.reconnecting,
        lastError: 'connect_timeout',
      );
      unawaited(_closeSocket());
      unawaited(_scheduleReconnect());
    });
  }

  void _cancelConnectTimeout() {
    _connectTimeout?.cancel();
    _connectTimeout = null;
  }

  void _recordPong() {
    _lastPongAt = DateTime.now();
    _resetPongWatchdog();
  }

  void _resetPongWatchdog() {
    _pongWatchdog?.cancel();
    _pongWatchdog = null;
  }

  Future<void> _scheduleReconnect() async {
    if (_manualDisconnect) {
      return;
    }
    if (_reconnectScheduled) {
      return;
    }
    // Background without Halo: do not keep re-opening a socket iOS will
    // suspend again. The server marks the user offline and pushes instead;
    // resume reconnects.
    if (!_keepsSocket) {
      _log.info('WebSocket down in background (no Halo) — reconnect on resume');
      _setPhase(RealtimeConnectionPhase.disconnected);
      return;
    }
    // It never gives up while it keeps a socket (foreground, or backgrounded
    // with Halo linked): past the budget it keeps trying at the longest delay.
    // A walk can drop the socket for minutes, and in the background the
    // attempt count only resets after a socket stayed up, so a cap here
    // ended the socket for good after a dozen short drops.

    if (_reconnectAttempt < RealtimeConstants.maxReconnectAttempts) {
      _reconnectAttempt += 1;
    }
    _reconnectScheduled = true;
    _setPhase(
      RealtimeConnectionPhase.reconnecting,
      reconnectAttempt: _reconnectAttempt,
    );

    final delay = _backoffDelay(_reconnectAttempt);
    _cancelReconnectTimer();
    _reconnectTimer = Timer(delay, () {
      _reconnectScheduled = false;
      unawaited(_connect());
    });
  }

  /// Reconnect after the socket's access token expired: reuse a token an
  /// HTTP refresh already stored, else force one refresh. Snapshot owners
  /// reload on the connected edge. A transient refresh failure keeps the
  /// login and falls back to backoff; a rejected refresh signs out inside
  /// [AccessTokenRefresher].
  Future<void> _reconnectWithFreshToken() async {
    final usedToken = _socketToken;
    _setPhase(RealtimeConnectionPhase.reconnecting, lastError: 'token_expired');
    await _closeSocket();
    if (_manualDisconnect) {
      return;
    }
    final refresher = ref.read(accessTokenRefresherProvider);
    var token = await refresher.waitForRefresh();
    if (token != null && token.isNotEmpty && token == usedToken) {
      token = await refresher.refreshAccessToken();
    }
    if (_manualDisconnect) {
      return;
    }
    if (token == null || token.isEmpty) {
      unawaited(_scheduleReconnect());
      return;
    }
    _resetBackoff();
    await _connect();
  }

  void _setPhase(
    RealtimeConnectionPhase phase, {
    String? userId,
    int? reconnectAttempt,
    String? lastError,
    bool clearError = false,
  }) {
    final next = state.copyWith(
      phase: phase,
      userId: userId,
      reconnectAttempt: reconnectAttempt,
      lastError: lastError,
      clearError: clearError,
    );
    if (next.phase == state.phase &&
        next.userId == state.userId &&
        next.reconnectAttempt == state.reconnectAttempt &&
        next.lastError == state.lastError) {
      return;
    }
    state = next;
  }

  Duration _backoffDelay(int attempt) {
    final seconds =
        RealtimeConstants.initialReconnectDelay.inSeconds *
        (1 << (attempt - 1));
    final capped = seconds.clamp(
      RealtimeConstants.initialReconnectDelay.inSeconds,
      RealtimeConstants.maxReconnectDelay.inSeconds,
    );
    return Duration(seconds: capped);
  }

  void _enqueueOutbound(String encoded) {
    if (_outboundQueue.length >= RealtimeConstants.maxOutboundQueueSize) {
      _outboundQueue.removeAt(0);
    }
    _outboundQueue.add(encoded);
  }

  void _flushOutboundQueue() {
    if (_channel == null || _outboundQueue.isEmpty) {
      return;
    }
    final pending = List<String>.from(_outboundQueue);
    _outboundQueue.clear();
    for (final frame in pending) {
      try {
        _channel!.sink.add(frame);
      } catch (e, st) {
        _log.warning('Failed to flush queued WebSocket message', e, st);
        _enqueueOutbound(frame);
      }
    }
  }

  Future<void> _closeSocket() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _resetPongWatchdog();
    _cancelConnectTimeout();
    await _socketSub?.cancel();
    _socketSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    // A cancelled timer must not leave the scheduled flag set, or every later
    // _scheduleReconnect() bails out and the socket never comes back.
    _reconnectScheduled = false;
  }

  void _resetBackoff() {
    _reconnectAttempt = 0;
    _cancelReconnectTimer();
  }

  Future<void> _teardown() async {
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _cancelReconnectTimer();
    await _closeSocket();
  }
}
