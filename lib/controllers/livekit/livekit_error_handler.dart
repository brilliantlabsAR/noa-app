part of '../livekit_controller.dart';

// =============================================================================
// Error Handler — connection error routing, network disconnection/timeout
// handling, reconnection scheduling, error history, and diagnostics.
// =============================================================================

mixin _LiveKitErrorHandler on _$LiveKitController {
  // ── Fields owned by this mixin ─────────────────────────────────────────────
  int _connectionRetryCount = 0;
  DateTime? _lastApiError;
  // ignore: prefer_final_fields
  int _consecutiveApiErrors = 0;
  final List<Map<String, dynamic>> _errorHistory = [];
  int _totalErrorCount = 0;
  Timer? _reconnectionTimer;
  Timer? _connectivityLossDebounce;
  StreamSubscription? _connectivityReconnectSub;

  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  Room? get _room;

  // Methods implemented in RoomManager
  Future<void> _joinRoom(
    ConnectionDetails connectionDetails, {
    // ignore: unused_element_parameter
    bool phaseAlreadyClaimed = false,
  });
  Future<void> _tearDownRoomAndMarkDisconnected();
  Future<void> _tearDownRoomResources({
    // ignore: unused_element_parameter
    bool preserveVoiceSession = false,
  });
  Room _buildFreshRoom();
  set _room(Room? room);
  set _awaitingConnectivityRejoin(bool value);
  Future<ConnectionDetails> _ensureUsableConnectionDetails({
    // ignore: unused_element_parameter
    bool forceRefresh = false,
  });

  // Public method on concrete class
  Future<void> initialize(BrilliantDevice device);
  Future<bool> rejoinAfterConnectivityRestored();

  // ===========================================================================
  // Top-level error dispatcher
  // ===========================================================================

  Future<void> _handleConnectionError(
    String operation,
    Object error,
    BrilliantDevice? device, {
    bool isRecoverable = true,
  }) async {
    final errorMessage = error.toString();
    _logLivekitError(operation, error, device, {
      'isRecoverable': isRecoverable,
    });

    final connectivityService = ref.read(connectivityMonitoringServiceProvider);
    await connectivityService.forceCheck();

    final isConnected = ref.read(isConnectedProvider);

    if (!isConnected) {
      await _handleNetworkDisconnection(operation, error, device);
    } else if (errorMessage.contains('Connection reset by peer') ||
        errorMessage.contains('Connection closed') ||
        errorMessage.contains('Socket exception')) {
      await _handleNetworkConnectionError(
        operation,
        error,
        device,
        isRecoverable,
      );
    } else if (errorMessage.toLowerCase().contains('timeout')) {
      await _handleTimeoutError(operation, error, device);
    } else {
      await _markRoomFailed(operation, error, isRecoverable);
    }
  }

  // ===========================================================================
  // Error logging & diagnostics
  // ===========================================================================

  void _logLivekitError(
    String operation,
    Object error,
    BrilliantDevice? device,
    Map<String, dynamic>? additionalContext,
  ) {
    _totalErrorCount++;
    final record = {
      'timestamp': DateTime.now().toIso8601String(),
      'operation': operation,
      'error': error.toString(),
      'errorType': error.runtimeType.toString(),
      'deviceId': device?.device.remoteId.toString(),
      'deviceType': device?.type.name,
      'livekitState': {
        'roomStatus': state.roomStatus.name,
        'frameState': state.sessionPhase.name,
        'isStreaming': state.isCaptureSessionActive,
        'isAudioStreaming': state.isMicUplinkActive,
        'connectionRetryCount': _connectionRetryCount,
        'consecutiveApiErrors': _consecutiveApiErrors,
      },
      'roomInfo': _room != null
          ? {
              'connectionState': _room!.connectionState.name,
              'hasAgent': state.agent != null,
              'agentSubscribed': state.agent?.isSubscribed ?? false,
            }
          : null,
      'connectivity': _getConnectivityInfo(),
      'additionalContext': additionalContext ?? {},
    };

    _errorHistory.add(record);
    if (_errorHistory.length > LiveKitConfig.maxErrorHistory) {
      _errorHistory.removeAt(0);
    }

    if (operation.contains('API') && _consecutiveApiErrors > 3) {
      _log.severe(
        'CRITICAL API ERROR — $operation: $error ($_consecutiveApiErrors consecutive)',
      );
    } else if (error.toString().contains('Connection reset by peer')) {
      _log.warning('CONNECTION RESET — $operation: $error');
    } else if (_connectionRetryCount > 2) {
      _log.warning(
        'REPEATED ERROR — $operation: $error (retry $_connectionRetryCount/${LiveKitConfig.maxConnectionRetries})',
      );
    } else {
      _log.warning('LIVEKIT ERROR — $operation: $error');
    }

    // Guard jsonEncode behind log level to avoid wasted CPU in release builds
    if (_log.isLoggable(Level.FINE)) {
      _log.fine('LiveKit error context: ${jsonEncode(record)}');
    }
  }

  Map<String, dynamic> _getConnectivityInfo() {
    try {
      return ref.read(connectivityMonitoringServiceProvider).getDetailedInfo();
    } catch (e) {
      return {'error': 'Could not get connectivity info: $e'};
    }
  }

  Map<String, dynamic> _analyzeLivekitErrorPatterns() {
    if (_errorHistory.isEmpty) return {};

    final ops = _errorHistory.map((e) => e['operation'] as String).toList();
    final freq = <String, int>{};
    for (final op in ops) {
      freq[op] = (freq[op] ?? 0) + 1;
    }

    return {
      'roomConnectionIssues': ops
          .where((o) => o.toLowerCase().contains('room'))
          .length,
      'agentCommunicationIssues': ops
          .where((o) => o.toLowerCase().contains('agent'))
          .length,
      'streamingIssues': ops
          .where((o) => o.toLowerCase().contains('stream'))
          .length,
      'hasRepeatedConnectionResets':
          _errorHistory
              .where(
                (e) =>
                    (e['error'] as String).contains('Connection reset by peer'),
              )
              .length >
          2,
      'hasHighApiFailureRate': _consecutiveApiErrors > 3,
      'mostProblematicOperation': freq.isEmpty
          ? null
          : freq.entries.reduce((a, b) => a.value > b.value ? a : b).key,
    };
  }

  Map<String, dynamic> generateLivekitErrorReport() {
    return {
      'summary': {
        'totalErrors': _totalErrorCount,
        'errorHistorySize': _errorHistory.length,
        'connectionRetryCount': _connectionRetryCount,
        'consecutiveApiErrors': _consecutiveApiErrors,
        'lastApiError': _lastApiError?.toIso8601String(),
      },
      'currentState': {
        'roomStatus': state.roomStatus.name,
        'frameState': state.sessionPhase.name,
        'isStreaming': state.isCaptureSessionActive,
        'connectionDetails': state.connectionDetails != null,
        'hasAgent': state.agent != null,
        'lastError': state.lastError,
      },
      'roomState': _room != null
          ? {
              'connectionState': _room!.connectionState.name,
              'localParticipant': _room!.localParticipant != null,
              'remoteParticipantsCount': _room!.remoteParticipants.length,
            }
          : null,
      'connectivity': _getConnectivityInfo(),
      'recentErrors': _errorHistory.take(10).toList(),
      'errorPatterns': _analyzeLivekitErrorPatterns(),
    };
  }

  // ===========================================================================
  // Specific error type handlers
  // ===========================================================================

  Future<void> _handleNetworkDisconnection(
    String operation,
    Object error,
    BrilliantDevice? device,
  ) async {
    _log.warning('[NET] Disconnected during $operation');
    final wasStreaming = state.isCaptureSessionActive;
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.noInternet,
      sessionPhase: SessionPhase.disconnected,
      lastError: 'No network connection. Waiting for reconnection.',
      isCaptureSessionActive: false,
      isMicUplinkActive: false,
      isPhotoTimerRunning: false,
    );
    if (wasStreaming && device != null) {
      // Internet only — BLE is up. Keep the on-device pipeline (VAS, LC3
      // decoder, Halo mic) live for the rejoin instead of tearing it down.
      final soft =
          VasCapability.isSupported(device) &&
          !ref.read(glasslessModeNotifierProvider);
      if (soft) {
        _awaitingConnectivityRejoin = true;
      }
      await _tearDownCaptureSession(
        device,
        unloadModels: !soft,
        preserveDisplay: soft,
        preserveMicListening: soft,
      );
    }
    _rejoinWhenNetworkRestored();
  }

  Future<void> _handleNetworkConnectionError(
    String operation,
    Object error,
    BrilliantDevice? device,
    bool isRecoverable,
  ) async {
    _log.warning('[NET] Connection error during $operation: $error');
    if (isRecoverable &&
        _connectionRetryCount < LiveKitConfig.maxConnectionRetries) {
      await _attemptConnectionRecovery(operation, device);
    } else {
      _log.severe('[NET] Not recoverable or max retries reached');
      state = state.copyWith(
        roomStatus: RoomConnectionStatus.failed,
        sessionPhase: SessionPhase.disconnected,
        lastError: 'Connection failed during $operation: $error',
      );
      await _tearDownRoomAndMarkDisconnected();
    }
  }

  Future<void> _handleTimeoutError(
    String operation,
    Object error,
    BrilliantDevice? device,
  ) async {
    _log.warning('[NET] Timeout during $operation: $error');
    state = state.copyWith(
      lastError: 'Operation timeout: $operation',
      sessionPhase: SessionPhase.disconnected,
    );
    final op = operation.toLowerCase();
    if (op.contains('room') ||
        op.contains('agent') ||
        op.contains('livekit') ||
        op.contains('initialization') ||
        op.contains('token')) {
      await _attemptConnectionRecovery(operation, device);
    }
  }

  Future<void> _markRoomFailed(
    String operation,
    Object error,
    bool isRecoverable,
  ) async {
    _log.severe('[NET] Error during $operation: $error');
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.failed,
      sessionPhase: SessionPhase.disconnected,
      lastError: isRecoverable
          ? 'Error during $operation: $error. May be retried.'
          : 'Critical error during $operation: $error',
    );
  }

  // ===========================================================================
  // Reconnection / recovery
  // ===========================================================================

  Future<void> _attemptConnectionRecovery(
    String operation,
    BrilliantDevice? device,
  ) async {
    if (state.device == null ||
        device == null ||
        state.device?.device.remoteId.str != device.device.remoteId.str) {
      _log.info('[RECOVERY] Skipping: no active BLE device or device changed');
      return;
    }

    _connectionRetryCount++;
    _log.info(
      '[RECOVERY] Attempt $_connectionRetryCount/${LiveKitConfig.maxConnectionRetries} for $operation',
    );

    final delaySecs =
        LiveKitConfig.baseRetryDelay.inSeconds *
        (1 << (_connectionRetryCount - 1).clamp(0, 4));
    final retryDelay = Duration(seconds: delaySecs);

    state = state.copyWith(
      roomStatus: RoomConnectionStatus.reconnecting,
      lastError:
          'Reconnecting... (attempt $_connectionRetryCount/${LiveKitConfig.maxConnectionRetries})',
    );

    await Future.delayed(retryDelay);

    if (!ref.mounted) {
      return;
    }
    try {
      if (operation.contains('room') || operation.contains('agent')) {
        // Always rebuild Room/SignalClient — never rejoin on a zombie socket.
        try {
          await _tearDownRoomResources();
        } catch (_) {}
        _room = _buildFreshRoom();
        final details = await _ensureUsableConnectionDetails();
        await _room!.prepareConnection(
          details.serverUrl,
          details.participantToken,
        );
        await _joinRoom(details);
      } else {
        await initialize(device);
      }
      _connectionRetryCount = 0;
    } catch (recoveryError) {
      _log.warning('[RECOVERY] Attempt failed: $recoveryError');
      state = state.copyWith(connectionDetails: null);
      if (isUnrecoverableLiveKitTokenError(recoveryError)) {
        _log.warning('[RECOVERY] Unrecoverable token error — aborting');
        state = state.copyWith(
          roomStatus: RoomConnectionStatus.failed,
          sessionPhase: SessionPhase.disconnected,
          lastError: 'Recovery failed: $recoveryError',
        );
        return;
      }
      if (_connectionRetryCount < LiveKitConfig.maxConnectionRetries) {
        _reconnectionTimer = Timer(retryDelay, () {
          if (ref.mounted) {
            _attemptConnectionRecovery(operation, device);
          }
        });
      } else {
        state = state.copyWith(
          roomStatus: RoomConnectionStatus.failed,
          sessionPhase: SessionPhase.disconnected,
          lastError:
              'Recovery failed after ${LiveKitConfig.maxConnectionRetries} attempts',
        );
      }
    }
  }

  void _rejoinWhenNetworkRestored() {
    _reconnectionTimer?.cancel();
    unawaited(_connectivityReconnectSub?.cancel());
    _connectivityReconnectSub = null;

    Future<void> tryRestore() async {
      if (!ref.mounted) {
        return;
      }
      final isConnected = ref.read(isConnectedProvider);
      final canReachApi = ref.read(canReachApiProvider);
      if (!isConnected || !canReachApi || state.device == null) {
        return;
      }
      _reconnectionTimer?.cancel();
      unawaited(_connectivityReconnectSub?.cancel());
      _connectivityReconnectSub = null;
      _log.info('[RECONNECT] Network restored — re-initializing');
      try {
        _connectionRetryCount = 0;
        if (await rejoinAfterConnectivityRestored()) {
          return;
        }
        await initialize(state.device!);
      } catch (error) {
        _log.warning('[RECONNECT] Re-init failed: $error');
        await _handleConnectionError(
          'network restoration',
          error,
          state.device,
        );
      }
    }

    // Cancel poll as soon as connectivity stream reports online.
    _connectivityReconnectSub = ref
        .read(connectivityMonitoringServiceProvider)
        .stateStream
        .listen((_) => unawaited(tryRestore()));

    // Coarse fallback poll (cancels on success).
    _reconnectionTimer = Timer.periodic(
      LiveKitConfig.reconnectionPollInterval,
      (_) => unawaited(tryRestore()),
    );
  }

  // Abstract stubs — implemented in other mixins
  Future<void> _tearDownCaptureSession(
    BrilliantDevice device, {
    bool? unloadModels,
    bool preserveDisplay = false,
    bool preserveMicListening = false,
  });
}
