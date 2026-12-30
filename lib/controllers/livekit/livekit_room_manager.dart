part of '../livekit_controller.dart';

// Sentinel thrown by _tearDownRoomResources when it cancels an in-progress
// _connectionCompleter.
class _SessionCleanupException implements Exception {
  const _SessionCleanupException();
  @override
  String toString() => 'LiveKit session cleaned up before completion';
}

// =============================================================================
// Room Manager — join/leave/teardown, state-machine transitions,
// participant & track events, VAS model loading, device-connection listener.
// =============================================================================

mixin _LiveKitRoomManager on _$LiveKitController {
  // ── Fields owned by this mixin ─────────────────────────────────────────────
  Room? _room;
  EventsListener<RoomEvent>? _roomListener;

  /// Cancels the `participant.events` subscription on the registered agent.
  /// Attribute events (quota, lk.agent.state) arrive only through it.
  Future<void> Function()? _agentEventsCancel;
  ConnectionState? _trackedRoomConnectionState;
  void Function()? _roomConnectionStateBackupListener;
  Completer<void>? _connectionCompleter;
  StreamSubscription? _connectionStream;
  _JoinPhase _joinPhaseValue = _JoinPhase.idle;
  Completer<void>? _joinPhaseIdleCompleter;

  _JoinPhase get _joinPhase => _joinPhaseValue;

  set _joinPhase(_JoinPhase phase) {
    _joinPhaseValue = phase;
    if (phase == _JoinPhase.idle) {
      final waiter = _joinPhaseIdleCompleter;
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete();
      }
      _joinPhaseIdleCompleter = null;
    }
  }

  bool _leavingDueToBle = false;
  bool _roomFullyConnected = false;
  bool _transcriptionReady = false;
  Completer<void>? _roomReadyCompleter;
  Timer? _dropRejoinTimer;

  /// connectionState went to disconnected; the SDK event with the real reason
  /// is still on its way. See [_onRoomConnectionStateBackup].
  Timer? _backupDisconnectTimer;

  /// Rejoin delay / give-up from the SDK disconnect reason of the current drop.
  final LiveKitRejoinPolicy _rejoinPolicy = LiveKitRejoinPolicy();

  /// Soft auto-rejoin kept the voice-session hold so iOS/Android do not suspend
  /// us between room teardown and rejoin. Skip the next [acquireVoiceSession]
  /// on join to avoid double-hold leak.
  bool _voiceHoldPreservedForSoftRejoin = false;

  /// Bumped on every teardown / mode switch / force reset so stale async work
  /// (join, VAS load, enrollment, phone mic) can no-op after await boundaries.
  int _sessionGeneration = 0;

  /// Last generation for which [_tearDownRoomResources] completed VIC teardown.
  int? _lastTornDownSessionGen;

  /// When [initializeGlassless] arrives during join/leave, retry once idle.
  bool _pendingGlasslessInit = false;

  /// The session generation of the Phone-mode join in progress, and when it
  /// claimed the join. Orphan recovery leaves a live claim alone
  /// ([isLiveJoinClaim]).
  int? _joinClaimGen;
  DateTime? _joinClaimedAt;

  /// A Phone-mode join of the current session is still running
  /// ([isLiveJoinClaim]) and the app is still in Phone mode.
  bool get _phoneJoinLive =>
      // Switched to Halo meanwhile: the Phone join is not protected, so
      // Halo's initialize can take over.
      ref.read(glasslessModeNotifierProvider) &&
      isLiveJoinClaim(
        joining: _joinPhase == _JoinPhase.joining,
        claimGen: _joinClaimGen,
        currentGen: _sessionGeneration,
        claimedAt: _joinClaimedAt,
        now: DateTime.now(),
      );

  /// Session of the Halo join now running in [_enterJoiningState].
  int? _haloJoinClaimGen;
  DateTime? _haloJoinClaimedAt;

  /// A Halo join of the current session is still running. While it fetches
  /// its token the room is not connecting yet, which looks abandoned.
  bool get _haloJoinLive =>
      !ref.read(glasslessModeNotifierProvider) &&
      isLiveJoinClaim(
        joining:
            _joinPhase == _JoinPhase.joining ||
            state.roomStatus == RoomConnectionStatus.connecting ||
            state.roomStatus == RoomConnectionStatus.preparing,
        claimGen: _haloJoinClaimGen,
        currentGen: _sessionGeneration,
        claimedAt: _haloJoinClaimedAt,
        now: DateTime.now(),
      );

  /// In-flight VAS model load shared by [_awaitVasModelLoading].
  Future<void>? _vasModelLoadFuture;

  /// True while connect-time VAS load (voice + optional CLIP/Gemma/VLM disk) runs.
  ///
  /// Mid-load enroll must not arm “Say Hey Noa” until this clears — otherwise
  /// WW fights ANE with Scene Gate / Caption Embedding startModel.
  bool get isConnectModelLoadInFlight => _vasModelLoadFuture != null;

  /// LiveKit dropped while connect-time model load was still running.
  /// Soft-rejoin after models finish (do not abort downloads / compile).
  bool _pendingSoftRejoinAfterVasLoad = false;

  /// A connect-time load really had to load session models, so the user is
  /// owed one "Noa is ready" notification. Stays set across a mid-load room
  /// drop; soft rejoins with resident models never set it.
  bool _readyNotificationOwed = false;

  /// A soft rejoin is parked until connectivity returns. Retrying offline
  /// only fails through the interceptor and hard-tears the voice pipeline.
  bool _awaitingConnectivityRejoin = false;

  /// Set before the soft stop of a drop that will rejoin, cleared once the
  /// rejoin timer / pending flag is armed. In between, roomStatus is already
  /// disconnected and no timer exists, yet a turn finishing then must be held.
  bool _softRejoinIntended = false;

  /// A LiveKit rejoin is pending (timer, post-model-load, or waiting for
  /// connectivity). The display must not announce a disconnect meanwhile.
  bool get isSoftRejoinPending =>
      _softRejoinIntended ||
      _dropRejoinTimer != null ||
      _backupDisconnectTimer != null ||
      _pendingSoftRejoinAfterVasLoad ||
      _awaitingConnectivityRejoin;

  bool _connectivityRejoinInFlight = false;

  /// Connectivity is back after a soft (VAS-preserving) drop: rejoin the
  /// same way instead of a full re-initialize. Returns false when no soft
  /// rejoin was parked, so the caller falls back to [initialize]. Both the
  /// connectivity listener and the reconnection poll call this; the flag
  /// keeps the second caller from starting a parallel join.
  Future<bool> rejoinAfterConnectivityRestored() async {
    if (!_awaitingConnectivityRejoin) {
      return false;
    }
    final device = state.device;
    if (device == null || !ref.mounted) {
      return false;
    }
    if (_connectivityRejoinInFlight ||
        _joinPhase == _JoinPhase.joining ||
        _joinPhase == _JoinPhase.leaving) {
      _log.info('[CONNECTIVITY] Soft rejoin already in flight');
      return true;
    }
    _connectivityRejoinInFlight = true;
    try {
      _log.info('[CONNECTIVITY] Soft rejoin after connectivity restore');
      await _enterIdleState(device, preserveVasModels: true);
    } finally {
      _connectivityRejoinInFlight = false;
    }
    return true;
  }

  int _bumpSessionGeneration() {
    _sessionGeneration++;
    return _sessionGeneration;
  }

  bool _isSessionGenCurrent(int gen) => gen == _sessionGeneration;

  void _cancelDeviceConnectionListener() {
    _connectionStream?.cancel();
    _connectionStream = null;
  }

  // ── Abstract cross-mixin dependencies ─────────────────────────────────────
  // Fields owned by other mixins that this mixin reads/writes.
  // Session strategy (owned by LiveKitController).
  set _boundSessionBehavior(VoiceSessionBehavior? v);
  VoiceSessionBehavior get _sessionBehavior;

  StreamSubscription? get _audioSubscription;

  set _audioSubscription(StreamSubscription? v);

  StreamSubscription<Uint8List>? get _lc3DecoderSub;

  set _lc3DecoderSub(StreamSubscription<Uint8List>? v);

  Future<void> _startPhoneMicStreaming();
  Future<void> _stopPhoneMicStreaming();

  /// Post–speaker-enrollment capture arm (implemented on [LiveKitController]).
  Future<void> resumeCaptureAfterSpeakerEnrollment({bool delayed = false});

  /// Enrolled + speaker-id model resident (implemented on [LiveKitController]).
  Future<bool> _ensureSpeakerIdGatingReadyForCapture();

  /// Implemented by [_LiveKitGlasslessHandler] — used to drain deferred Phone init.
  Future<void> initializeGlassless();

  List<Uint8List> get _audioBuffer;

  StreamSubscription? get _photoSubscription;

  set _photoSubscription(StreamSubscription? v);

  Timer? get _photoTimer;
  // ignore: unused_element
  set _photoTimer(Timer? v);
  set _rxPhoto(RxPhoto? v);
  set _rxAudio(RxAudio? v);
  RxPhoto _buildRxPhoto(BrilliantDevice device);
  void _stopPeriodicPhotoCapture({bool keepVisionWarm = false});
  Future<void> _syncAecHaloMicSession({required bool haloMic});
  UserPrefs get _userPrefs;
  // ignore: unused_element
  bool get _captureStopped;
  // ignore: unused_element
  set _captureStopped(bool v);
  set _captureSessionStarted(bool v);
  bool get _liveKitPausedForCharging;
  bool get _chargingRoomRejoinInFlight;
  Future<void> rejoinLiveKitRoomAfterCharging();

  // Methods owned by TranscriptionHandler used during teardown.
  void _commitCurrentUtterance();
  Future<void> _persistPendingTranscriptChunks();
  String? get _sessionId;
  set _sessionId(String? v);
  // ignore: unused_element
  DateTime? get _sessionStart;
  // ignore: unused_element
  set _sessionStart(DateTime? v);

  // Cross-mixin field stubs — owned by ErrorHandler
  int get _consecutiveApiErrors;
  set _consecutiveApiErrors(int v);
  // ignore: unused_element
  DateTime? get _lastApiError;
  // ignore: unused_element
  set _lastApiError(DateTime? v);

  // Methods/fields owned by _LiveKitTranscriptionHandler (voice mode detection)
  bool get _lastInputWasVoice;
  set _lastInputWasVoice(bool v);
  DateTime? get _textQueuedAt;
  set _textQueuedAt(DateTime? v);

  // Methods owned by _LiveKitChatHandler (in-flight query across a reconnect)
  Future<void> _resendPendingChatIfAny({required String reason});
  void _clearPendingChatResend({required String reason});
  void _notePendingChatAgentAck();
  void _notePendingChatRoomDropped();

  // Methods owned by _LiveKitLocationHandler — see [LocationUpdateCoordinator].

  static const int _textTurnWindowMs = 6000;

  // ===========================================================================
  // Initialization helpers
  // ===========================================================================

  /// Photo capture prefs are loaded from local storage (synced from `GET /users/me/`).
  /// Tune/language/voice are synced from `GET /users/me/` via [ProfilePrefsSync].
  // Called from other mixins through their abstract stubs.
  // ignore: unused_element
  void _loadPersistedPhotoPrefs() {
    try {
      state = state.copyWith(photosEnabled: _userPrefs.photosEnabledPref);
    } catch (_) {
      // Fallback to defaults already in state
    }
  }

  // Called from other mixins through their abstract stubs.
  // ignore: unused_element
  Future<void> _forceConnectivityCheck() async {
    final svc = ref.read(connectivityMonitoringServiceProvider);
    await svc.forceCheck();
    final ok = ref.read(isConnectedProvider);
    if (!ok) {
      _log.warning(
        '[INIT] No connectivity detected — proceeding anyway; LiveKit will surface errors.',
      );
    }
  }

  /// Creates a fresh Room and listener pair. Disposes any prior instance first.
  Room _buildFreshRoom() {
    if (_room != null) {
      _log.info('[ROOM] Disposing existing room before creating new one');
      _detachRoomConnectionStateBackup();
      _roomListener?.listeners.forEach((l) => l.cancel());
      _roomListener = null;
      try {
        // Disconnect first so SignalClient stops pinging a dead socket.
        if (_room!.connectionState != ConnectionState.disconnected) {
          unawaited(_room!.disconnect());
        }
      } catch (e) {
        _log.fine('[ROOM] Error disconnecting old room: $e');
      }
      try {
        _room!.dispose();
      } catch (e) {
        _log.fine('[ROOM] Error disposing old room: $e');
      }
      _room = null;
    }
    final room = Room(roomOptions: const RoomOptions());
    _roomListener = room.createListener();
    _attachRoomConnectionStateBackup(room);
    return room;
  }

  void _attachRoomConnectionStateBackup(Room room) {
    _detachRoomConnectionStateBackup();
    _trackedRoomConnectionState = room.connectionState;
    _roomConnectionStateBackupListener = () {
      _onRoomConnectionStateBackup(room);
    };
    room.addListener(_roomConnectionStateBackupListener!);
  }

  void _detachRoomConnectionStateBackup() {
    _backupDisconnectTimer?.cancel();
    _backupDisconnectTimer = null;
    if (_room != null && _roomConnectionStateBackupListener != null) {
      _room!.removeListener(_roomConnectionStateBackupListener!);
    }
    _roomConnectionStateBackupListener = null;
    _trackedRoomConnectionState = null;
  }

  void _onRoomConnectionStateBackup(Room room) {
    final current = room.connectionState;
    if (current == _trackedRoomConnectionState) {
      return;
    }
    _trackedRoomConnectionState = current;

    // Silent media/signal heal — Noa panel shows Reconnecting… (no toast).
    if (current == ConnectionState.reconnecting) {
      if (_joinPhase == _JoinPhase.leaving || !ref.mounted) {
        return;
      }
      if (state.roomStatus == RoomConnectionStatus.reconnecting) {
        return;
      }
      _log.info('[ROOM] connectionState=reconnecting — media heal (no alert)');
      state = state.copyWith(roomStatus: RoomConnectionStatus.reconnecting);
      _dropAgentAttentionAck(reason: 'connection_state_reconnecting');
      return;
    }

    if (current == ConnectionState.connected &&
        state.roomStatus == RoomConnectionStatus.reconnecting) {
      _log.info('[ROOM] connectionState=connected after reconnect');
      state = state.copyWith(roomStatus: RoomConnectionStatus.connected);
      _dropAgentAttentionAck(reason: 'connection_state');
      unawaited(_onLiveKitSilentMediaHealed(reason: 'connection_state'));
      return;
    }

    if (current != ConnectionState.disconnected) {
      return;
    }
    if (_joinPhase == _JoinPhase.leaving) {
      return;
    }
    if (state.roomStatus == RoomConnectionStatus.disconnected ||
        state.roomStatus == RoomConnectionStatus.noInternet) {
      return;
    }

    // The SDK flips connectionState first and emits RoomDisconnectedEvent only
    // after its own cleanup. Handling the drop right here (no reason) tears
    // the listeners down before that event lands, so the real reason — and
    // the duplicateIdentity backoff — was lost, mostly in Phone mode. Give the
    // event a short head start; this path stays the backup if it never comes.
    if (_backupDisconnectTimer != null) {
      return;
    }
    _backupDisconnectTimer = Timer(_backupDisconnectGrace, () {
      _backupDisconnectTimer = null;
      if (!ref.mounted ||
          !identical(_room, room) ||
          room.connectionState != ConnectionState.disconnected ||
          _joinPhase == _JoinPhase.leaving ||
          state.roomStatus == RoomConnectionStatus.disconnected ||
          state.roomStatus == RoomConnectionStatus.noInternet) {
        return;
      }
      _log.info('[ROOM] Backup disconnect via connectionState listener');
      _handleRoomDisconnected(RoomDisconnectedEvent());
    });
  }

  static const Duration _backupDisconnectGrace = Duration(seconds: 1);

  // ===========================================================================
  // Connection details from REST API
  // ===========================================================================

  Future<ConnectionDetails> _getConnectionDetailsWithRetry() async {
    // Belt and braces under the pre-login consent page: no token, no room,
    // nothing reaches the cloud without the user's permission.
    if (!ref.read(cloudAiConsentProvider)) {
      throw StateError('Cloud AI consent not given');
    }
    for (var attempt = 1; attempt <= LiveKitConfig.apiMaxRetries; attempt++) {
      try {
        final userId = ref.read(appStateManagerProvider).userId;
        if (userId == null || userId.isEmpty) {
          throw Exception('No authenticated user');
        }

        final io = liveKitTokenIoModesForSession(
          isFullOnDevice:
              state.voiceSessionMode == VoiceSessionMode.fullOnDevice,
        );
        return await ref
            .read(livekitRepositoryProvider)
            .generateConnectionDetails(
              inputMode: io?.inputMode,
              outputMode: io?.outputMode,
            );
      } catch (error) {
        _consecutiveApiErrors++;
        _lastApiError = DateTime.now();
        _log.warning(
          '[API] Connection-details attempt $attempt/${LiveKitConfig.apiMaxRetries}: $error',
        );

        final errStr = error.toString().toLowerCase();
        if (errStr.contains('401') || errStr.contains('unauthorized')) {
          throw Exception('Authentication required to get LiveKit connection');
        }

        if (error is ApiException &&
            error.errorCode == invalidRealtimeKeyErrorCode) {
          rethrow;
        }

        if (error is ApiException &&
            error.isValidationError &&
            error.statusCode == 400) {
          rethrow;
        }

        if (attempt >= LiveKitConfig.apiMaxRetries) {
          rethrow;
        }

        final delaySecs = (1 << (attempt - 1)).clamp(1, 8);
        await Future.delayed(Duration(seconds: delaySecs));
      }
    }
    throw Exception(
      'Failed to get connection details after ${LiveKitConfig.apiMaxRetries} attempts',
    );
  }

  /// Reuses a still-valid cached token, otherwise refetches via the API.
  ///
  /// Callers must have a [Room] before [prepareConnection]. Does not prepare
  /// the socket here so a fresh room can be built first on retry.
  Future<ConnectionDetails> _ensureUsableConnectionDetails({
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh) {
      final cached = liveKitCachedDetailsIfUsable(state.connectionDetails);
      if (cached != null &&
          liveKitAgentMatchesByokKey(
            cached.agentName,
            realtimeKeySaved: byokRealtimeKeySaved(ref.read),
          )) {
        return cached;
      }
    }

    if (state.connectionDetails != null) {
      _log.info(
        '[TOKEN] Cached LiveKit token expired, unusable or for another '
        'agent (${state.connectionDetails!.agentName}) — refetching',
      );
      state = state.copyWith(connectionDetails: null);
    }

    final details = await _getConnectionDetailsWithRetry();
    if (!ref.mounted) {
      return details;
    }
    ref
        .read(quotaNotifierProvider.notifier)
        .configureSession(agentName: details.agentName);
    state = state.copyWith(connectionDetails: details);
    return details;
  }

  // ===========================================================================
  // State-machine transitions
  // ===========================================================================

  Future<void> _enterIdleState(
    BrilliantDevice device, {
    bool preserveVasModels = false,
  }) async {
    _log.info('[STATE] → idle');
    _joinPhase = _JoinPhase.idle;

    // Soft auto-rejoin: skip idle... flash; joining path owns the next UI.
    if (!preserveVasModels) {
      // enterIdleState() is self-contained: resets the Flutter cache, sends
      // SET_LAYOUT(textLayout), and renders 'idle...' in the correct sequence.
      await ref.read(displayControllerProvider.notifier).enterIdleState();
    } else {
      _log.info('[STATE] Soft idle — skipping idle display for auto-rejoin');
    }

    state = state.copyWith(sessionPhase: SessionPhase.idle);

    if (state.isInitialStartup) {
      state = state.copyWith(isInitialStartup: false);
    }

    final appState = ref.read(appStateManagerProvider);
    final canAutoJoin =
        !state.manuallyDisconnected &&
        state.device != null &&
        appState.isLoggedIn;

    if (!canAutoJoin) {
      return;
    }

    if (!ref.read(isConnectedProvider)) {
      // Every attempt would fail at the connectivity interceptor and, on
      // give-up, hard-tear the voice pipeline. Hold here; the connectivity
      // listener rejoins when the network is back.
      _awaitingConnectivityRejoin = preserveVasModels;
      _log.info(
        '[STATE] Offline — holding idle until connectivity returns '
        '(soft=$preserveVasModels)',
      );
      return;
    }

    // Circuit breaker
    if (state.consecutiveFailures >= LiveKitConfig.circuitBreakerMaxFailures) {
      final elapsed = state.lastFailureTime != null
          ? DateTime.now().difference(state.lastFailureTime!)
          : Duration.zero;
      if (elapsed < LiveKitConfig.circuitBreakerBackoff) {
        final remaining =
            LiveKitConfig.circuitBreakerBackoff.inSeconds - elapsed.inSeconds;
        _log.warning(
          '[CIRCUIT_BREAKER] Active: ${state.consecutiveFailures} failures, waiting ${remaining}s',
        );
        return;
      }
      _log.info('[CIRCUIT_BREAKER] Reset after backoff');
      state = state.copyWith(consecutiveFailures: 0, lastFailureTime: null);
    }

    await _enterJoiningState(device, preserveVasModels: preserveVasModels);
  }

  /// Binds [device] into LiveKit state and wires BLE listeners. Required before
  /// [_joinRoom] — VAS model load and capture activation read [state.device].
  void _bindDeviceForSession(BrilliantDevice device) {
    final realtime = byokRealtimeKeySaved(ref.read);
    // Every capability gate (uplink, playback, output mode, models) follows.
    VasCapability.setRealtimeAgentSession(realtime);
    final mode = VoiceSessionMode.resolve(realtimeAgent: realtime);
    _log.info(
      '[SESSION] VoiceSessionMode resolved → ${mode.name}'
      '${realtime ? ' (BYOK realtime: audio both ways)' : ''}',
    );
    final isHalo = device.type == BrilliantDeviceType.halo;
    LiveKitNativeAudioSession.setHaloCompanionSession(isHalo);
    // Coexist / skip exclusive focus only when TTS is on Halo BLE LC3 —
    // speaker / AirPods keep normal recover even with Halo mic linked.
    LiveKitNativeAudioSession.setHaloBleAudioOutput(
      isHalo &&
          LiveKitConfig.isHaloBleAudioRoute(ref.read(audioOutputProvider)),
    );
    state = state.copyWith(
      device: device,
      manuallyDisconnected: false,
      lastError: null,
      voiceSessionMode: mode,
    );
    _boundSessionBehavior = VoiceSessionBehavior.forMode(ref, mode);
    ref
        .read(conversationCoordinatorProvider.notifier)
        .bindVoiceSessionMode(mode);
    ref.read(sttAudioServiceProvider.notifier).bindVoiceSessionMode(mode);
    _rxPhoto = _buildRxPhoto(device);
    _rxAudio = RxAudio(streaming: true);
    _setupDeviceConnectionListener(device);
  }

  Future<void> _enterJoiningState(
    BrilliantDevice device, {
    bool preserveVasModels = false,
  }) async {
    _awaitingConnectivityRejoin = false;
    // Reset session so we start with a clean room
    await _fullSessionReset(unloadModels: !preserveVasModels);

    final claimGen = _sessionGeneration;
    _haloJoinClaimGen = claimGen;
    _haloJoinClaimedAt = DateTime.now();
    try {
      await _joinWithDevice(device, preserveVasModels: preserveVasModels);
    } finally {
      if (_haloJoinClaimGen == claimGen) {
        _haloJoinClaimGen = null;
        _haloJoinClaimedAt = null;
      }
    }
  }

  Future<void> _joinWithDevice(
    BrilliantDevice device, {
    required bool preserveVasModels,
  }) async {
    _bindDeviceForSession(device);

    _log.info('[STATE] → joining');
    state = state.copyWith(
      sessionPhase: SessionPhase.joining,
      roomStatus: RoomConnectionStatus.connecting,
    );

    await ref.read(displayControllerProvider.notifier).enterJoiningState();

    // Ensure room object exists
    if (_room == null) {
      try {
        _room = _buildFreshRoom();
      } catch (error) {
        _log.severe('[JOINING] Failed to create room: $error');
        state = state.copyWith(
          lastError: 'Failed to create room: $error',
          roomStatus: RoomConnectionStatus.failed,
          consecutiveFailures: state.consecutiveFailures + 1,
          lastFailureTime: DateTime.now(),
        );
        await _enterIdleState(device);
        return;
      }
    }

    ConnectionDetails details;
    try {
      details = await _ensureUsableConnectionDetails();
      await _room!.prepareConnection(
        details.serverUrl,
        details.participantToken,
      );
    } catch (error) {
      _log.severe('[JOINING] Failed to get connection details: $error');
      state = state.copyWith(
        lastError: 'Failed to get LiveKit connection details: $error',
        roomStatus: RoomConnectionStatus.failed,
        consecutiveFailures: state.consecutiveFailures + 1,
        lastFailureTime: DateTime.now(),
      );
      await _enterIdleState(device, preserveVasModels: preserveVasModels);
      return;
    }

    try {
      await _joinRoom(details);
    } catch (error) {
      _log.warning('[JOINING] _joinRoom failed: $error');
      state = state.copyWith(connectionDetails: null);
      await _retryJoinRoomQuickly(device, preserveVasModels: preserveVasModels);
    }
  }

  /// [preserveVasModels] carries the soft-rejoin intent through the retries:
  /// without it a failed retry fell back to a hard idle → joining cycle that
  /// stopped VAS, disposed the LC3 decoder and restarted the Halo mic three
  /// times during one internet blip.
  Future<void> _retryJoinRoomQuickly(
    BrilliantDevice device, {
    bool preserveVasModels = false,
  }) async {
    for (
      var attempt = 1;
      attempt <= LiveKitConfig.quickJoinMaxRetries;
      attempt++
    ) {
      if (!ref.mounted) {
        return;
      }
      if (!ref.read(isConnectedProvider)) {
        _log.info(
          '[QUICK_RETRY] No connectivity — waiting for restore instead of '
          'retrying',
        );
        state = state.copyWith(
          roomStatus: RoomConnectionStatus.noInternet,
          connectionDetails: null,
        );
        try {
          await _tearDownRoomResources(preserveVoiceSession: preserveVasModels);
        } catch (_) {}
        await _enterIdleState(device, preserveVasModels: preserveVasModels);
        return;
      }

      try {
        await Future.delayed(const Duration(milliseconds: 100));

        // Always dispose any half-alive SignalClient before retrying.
        _log.info(
          '[QUICK_RETRY] $attempt/${LiveKitConfig.quickJoinMaxRetries}: fresh room',
        );
        try {
          await _tearDownRoomResources(preserveVoiceSession: preserveVasModels);
        } catch (_) {}
        _room = _buildFreshRoom();

        final details = await _ensureUsableConnectionDetails();

        _log.info(
          '[QUICK_RETRY] $attempt/${LiveKitConfig.quickJoinMaxRetries}: preparing',
        );
        await _room!.prepareConnection(
          details.serverUrl,
          details.participantToken,
        );

        _log.info(
          '[QUICK_RETRY] $attempt/${LiveKitConfig.quickJoinMaxRetries}: joining',
        );
        final joinGen = _sessionGeneration;
        await _joinRoom(details);
        if (!ref.mounted) {
          return;
        }
        // _joinRoom also returns normally when it skipped or gave the join
        // away (already joining / leaving, superseded session, room dead after
        // model load → soft rejoin). That is not a success.
        // Ask the Room itself; a brief SDK `reconnecting` is still a live room
        // and must never be torn down by the retry below.
        final roomState = _room?.connectionState;
        final roomLive =
            roomState == ConnectionState.connected ||
            roomState == ConnectionState.reconnecting;
        if (roomLive) {
          _log.info('[QUICK_RETRY] Succeeded on attempt $attempt');
          return;
        }
        if (!_isSessionGenCurrent(joinGen) ||
            isSoftRejoinPending ||
            _joinPhase != _JoinPhase.idle ||
            state.manuallyDisconnected) {
          _log.info(
            '[QUICK_RETRY] $attempt/${LiveKitConfig.quickJoinMaxRetries}: join '
            'ended without a live room — recovery owned elsewhere '
            '(joinPhase=${_joinPhase.name}, '
            'softRejoinPending=$isSoftRejoinPending)',
          );
          return;
        }
        throw StateError('join returned without a connected room');
      } catch (e) {
        _log.warning(
          '[QUICK_RETRY] $attempt/${LiveKitConfig.quickJoinMaxRetries} failed: $e',
        );
        state = state.copyWith(connectionDetails: null);
        try {
          await _tearDownRoomResources(preserveVoiceSession: preserveVasModels);
        } catch (_) {}

        if (isUnrecoverableLiveKitTokenError(e)) {
          _log.warning(
            '[QUICK_RETRY] Unrecoverable token error — aborting retries',
          );
          state = state.copyWith(
            lastError: 'Join failed: $e',
            roomStatus: RoomConnectionStatus.failed,
            consecutiveFailures: state.consecutiveFailures + 1,
            lastFailureTime: DateTime.now(),
          );
          await _enterIdleState(device, preserveVasModels: preserveVasModels);
          return;
        }

        if (attempt < LiveKitConfig.quickJoinMaxRetries) {
          // Exponential backoff: 1s, 2s …
          final delaySecs =
              LiveKitConfig.quickJoinBaseDelay.inSeconds * (1 << (attempt - 1));
          await Future.delayed(Duration(seconds: delaySecs));
        } else {
          state = state.copyWith(
            lastError:
                'Join failed after ${LiveKitConfig.quickJoinMaxRetries} retries: $e',
            roomStatus: RoomConnectionStatus.failed,
            consecutiveFailures: state.consecutiveFailures + 1,
            lastFailureTime: DateTime.now(),
          );
          await _enterIdleState(device, preserveVasModels: preserveVasModels);
        }
      }
    }
  }

  // ===========================================================================
  // Room join / leave
  // ===========================================================================

  Future<void> _joinRoom(
    ConnectionDetails connectionDetails, {
    bool phaseAlreadyClaimed = false,
  }) async {
    if (_joinPhase == _JoinPhase.leaving) {
      _log.warning('[JOIN] Leaving in progress — skipping');
      return;
    }
    if (!phaseAlreadyClaimed && _joinPhase == _JoinPhase.joining) {
      _log.warning('[JOIN] Already joining — skipping');
      return;
    }
    if (_room != null && _room!.connectionState == ConnectionState.connected) {
      _log.warning('[JOIN] Already connected — skipping');
      return;
    }
    if (_room == null) {
      throw Exception('Room not initialized');
    }

    final joinGen = _sessionGeneration;
    final joinRoom = _room!;
    if (!phaseAlreadyClaimed) {
      _joinPhase = _JoinPhase.joining;
    }
    _log.info('[JOIN] Connecting to room');
    _rejoinPolicy.noteJoinStarted();
    state = state.copyWith(roomStatus: RoomConnectionStatus.connecting);

    _connectionCompleter = Completer<void>();
    // Only isCompleted is read; nothing awaits the future. Without this the
    // teardown / subscribe-failure completeError surfaces as an unhandled
    // async error (recorded as a fatal crash).
    _connectionCompleter!.future.ignore();

    _roomListener?.on<ParticipantConnectedEvent>(
      (e) => _handleParticipantConnected(e.participant),
    );
    _roomListener?.on<RoomDisconnectedEvent>(_handleRoomDisconnected);
    _roomListener?.on<RoomReconnectingEvent>((_) {
      if (!ref.mounted || _joinPhase == _JoinPhase.leaving) {
        return;
      }
      _log.info('[ROOM] RoomReconnectingEvent — silent Noa status update');
      state = state.copyWith(roomStatus: RoomConnectionStatus.reconnecting);
      _dropAgentAttentionAck(reason: 'reconnecting');
    });
    _roomListener?.on<RoomAttemptReconnectEvent>((e) {
      _log.info(
        '[ROOM] Reconnect attempt ${e.attempt}/${e.maxAttemptsRetry} '
        '(delayMs=${e.nextRetryDelaysInMs})',
      );
    });
    _roomListener?.on<RoomReconnectedEvent>((_) {
      if (!ref.mounted) {
        return;
      }
      _log.info('[ROOM] RoomReconnectedEvent — media path restored');
      state = state.copyWith(roomStatus: RoomConnectionStatus.connected);
      _dropAgentAttentionAck(reason: 'room_reconnected');
      unawaited(_onLiveKitSilentMediaHealed(reason: 'room_reconnected'));
      try {
        unawaited(ref.read(capturedSpeechPublisherProvider).flushPending());
        ref.read(glinerelConversingProbeProvider).flushPending();
      } catch (_) {}
    });

    try {
      _log.info('[JOIN] Ensuring programs are loaded from remote...');
      final programsFuture = ref.read(programsCatalogLoaderProvider.future);
      try {
        await programsFuture.timeout(const Duration(seconds: 2));
      } on TimeoutException {
        _log.info(
          '[JOIN] Programs catalog still loading — joining room without waiting',
        );
      }
    } catch (e) {
      _log.warning('[JOIN] Failed to load programs pre-connection: $e');
    }

    if (!_isSessionGenCurrent(joinGen) ||
        _joinPhase == _JoinPhase.leaving ||
        !ref.mounted) {
      if (_joinSuperseded(joinRoom)) {
        return;
      }
      _log.warning('[JOIN] Stale or interrupted before connect — aborting');
      await _tearDownRoomResources();
      if (_joinPhase == _JoinPhase.joining) {
        _joinPhase = _JoinPhase.idle;
      }
      return;
    }

    try {
      // The server picks the LiveKit URL; a release build joins only over
      // TLS (the room carries the user's audio, photos and location).
      final liveKitScheme = Uri.tryParse(connectionDetails.serverUrl)?.scheme;
      if (kReleaseMode && liveKitScheme != 'wss' && liveKitScheme != 'https') {
        throw StateError('LiveKit server URL must use wss in release builds');
      }
      await _awaitOrphanConnect();
      final connectFuture = joinRoom.connect(
        connectionDetails.serverUrl,
        connectionDetails.participantToken,
        // Longer connection/ICE tolerance so lock-screen scheduler hiccups
        // don't fail joins/rejoins. Note: signal ping interval/timeout are
        // dictated by the server JoinResponse (not client-configurable) —
        // the session keep-alive is what keeps pings answered while locked.
        connectOptions: const ConnectOptions(
          autoSubscribe: false,
          timeouts: Timeouts(
            connection: Duration(seconds: 15),
            debounce: Duration(milliseconds: 20),
            publish: Duration(seconds: 15),
            subscribe: Duration(seconds: 15),
            peerConnection: Duration(seconds: 30),
            iceRestart: Duration(seconds: 20),
          ),
        ),
      );
      _inFlightConnect = connectFuture;
      final dropped = Completer<void>();
      _connectDropped = dropped;
      try {
        await Future.any([connectFuture, dropped.future]);
        if (dropped.isCompleted) {
          _log.info('[JOIN] Room ended by the server during connect');
          throw const _SessionCleanupException();
        }
      } finally {
        if (identical(_connectDropped, dropped)) {
          _connectDropped = null;
        }
        if (identical(_inFlightConnect, connectFuture)) {
          _inFlightConnect = null;
        }
        if (dropped.isCompleted) {
          // Not waited for by the next join; make it leave if it still joins.
          unawaited(
            connectFuture.then(
              (_) => _disconnectOrphanRoom(joinRoom),
              onError: (_) {},
            ),
          );
        } else if (!identical(_room, joinRoom)) {
          _disconnectOrphanRoom(joinRoom);
        }
      }

      // Guard: check if we were cancelled during connect
      if (!_isSessionGenCurrent(joinGen) ||
          _joinPhase == _JoinPhase.leaving ||
          !ref.mounted ||
          _room == null) {
        if (_joinSuperseded(joinRoom)) {
          return;
        }
        _log.warning('[JOIN] Interrupted by leave or unmount — aborting');
        await _tearDownRoomResources();
        if (_joinPhase == _JoinPhase.joining) {
          _joinPhase = _JoinPhase.idle;
        }
        return;
      }

      _log.info('[JOIN] Connected: ${_room!.connectionState.name}');
      _rejoinPolicy.noteConnected();

      if (_voiceHoldPreservedForSoftRejoin) {
        _voiceHoldPreservedForSoftRejoin = false;
        unawaited(LiveKitNativeAudioSession.ensureVoiceSessionActive());
        _log.info(
          '[JOIN] Reusing preserved voice session hold from soft-rejoin',
        );
      } else {
        unawaited(
          LiveKitNativeAudioSession.acquireVoiceSession(reason: 'livekit_join'),
        );
      }

      _roomFullyConnected = true;
      await _setupTranscriptionHandler();
      _registerAgentChatStreamHandler();
      _transcriptionReady = true;
      _signalRoomReadyIfNeeded();
      _log.info('[JOIN] Room ready — transcription + lk.chat active');
      try {
        // No resetSession here: room ready also fires on a soft rejoin, and
        // a reset there renumbered the note speakers (spk_N) mid-session.
        // Teardown resets; the notes owed from the outage are flushed.
        unawaited(ref.read(capturedSpeechPublisherProvider).flushPending());
        ref.read(glinerelConversingProbeProvider).flushPending();
      } catch (_) {}

      state = state.copyWith(
        roomStatus: RoomConnectionStatus.connected,
        consecutiveFailures: 0,
        lastFailureTime: null,
      );

      // Set timezone and programs attributes
      if (_room!.localParticipant != null) {
        final tz = DateTime.now().timeZoneOffset.inMinutes.toString();
        final programsJson = programEntriesJson(
          ref.read(allProgramEntriesProvider),
        );

        // Dev Tools GLiNEREL: the agent marks Noa's replies nlp_expected.
        // Absent unless this session batches (store builds send no new key).
        _glinerelBatchSent = _glinerelBatching;
        _room!.localParticipant?.setAttributes({
          'tz': tz,
          'programs': programsJson,
          if (_glinerelBatchSent)
            GlinerelConversationWire.batchParticipantAttribute: 'true',
        });
      }

      // Register RPC tools
      try {
        await ref
            .read(livekitToolsControllerProvider.notifier)
            .attachToRoom(_room!);
      } catch (e) {
        _log.fine('[JOIN] Tools registration failed (non-fatal): $e');
      }

      // Handle already-present agents
      for (final p in _room!.remoteParticipants.values) {
        await _handleParticipantConnected(p);
      }

      // The room joins first; the settings model UI blocks until the tier
      // models load, then the voice pipeline starts.
      final sessionMode = state.voiceSessionMode;
      _log.info(
        '[JOIN] ${sessionMode.name} — LiveKit live; loading session models before voice pipeline',
      );
      if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
        _connectionCompleter!.complete();
      }

      final phoneMode = ref.read(glasslessModeNotifierProvider);
      final registry = ref.read(modelRegistryProvider);
      // Halo + fullOnDevice or own key only — hybrid/Phone never wait on VLM.
      final includeVision =
          SessionConnectModelGate.shouldIncludeVisionOnConnect(
            glasslessPhone: phoneMode,
            mode: sessionMode,
          );
      if (!phoneMode &&
          SessionConnectModelGate.shouldShowConnectModelUi(
            sessionMode,
            registry,
            includeVision: includeVision,
          )) {
        ref.read(bluetoothStatusProvider.notifier)
          ..setState(ModalDisplayState.aiModelLoading)
          ..setProgress(
            SessionConnectModelGate.connectUiProgress(
              registry,
              sessionMode,
              includeVision: includeVision,
            ),
            SessionConnectModelGate.connectUiPhaseLabel(
              registry,
              sessionMode,
              includeVision: includeVision,
            ),
          );
      }

      await _awaitVasModelLoading();

      if (_joinPhase == _JoinPhase.leaving) {
        _log.warning('[JOIN] Phase changed to leaving during wait — aborting');
        await _tearDownRoomResources();
        return;
      }

      final roomLiveAfterVas =
          _room != null &&
          _room!.connectionState == ConnectionState.connected &&
          state.roomStatus == RoomConnectionStatus.connected;
      if (!roomLiveAfterVas) {
        _joinPhase = _JoinPhase.idle;
        // Charging leave finishes as idle, not leaving — do not wake Halo
        // with startListening / photos via soft rejoin.
        if (_liveKitPausedForCharging) {
          _log.info(
            '[JOIN] Room not live after VAS load — charging pause, skip rejoin',
          );
        } else if (!state.manuallyDisconnected && state.device != null) {
          _log.warning(
            '[JOIN] Room not live after VAS load — ending join for soft rejoin',
          );
          _scheduleSoftRejoinAfterConnectLoad(
            reason: 'join_after_vas_room_dead',
          );
        }
        _drainPendingGlasslessInit();
        return;
      }

      _joinPhase = _JoinPhase.idle;
      _drainPendingGlasslessInit();
    } on TimeoutException {
      if (_joinSuperseded(joinRoom)) {
        return;
      }
      _log.warning('[JOIN] Timed out waiting for agent audio track');
      await _tearDownRoomResources();
      _joinPhase = _JoinPhase.idle;
      _drainPendingGlasslessInit();
      throw Exception('Failed to connect to agent: timed out');
    } on _SessionCleanupException {
      // Teardown fired while we were awaiting the agent audio track — this is
      // expected during ICE failures or manual disconnects. Already handled
      // upstream; suppress to avoid Crashlytics noise.
      if (_joinSuperseded(joinRoom)) {
        return;
      }
      _log.fine('[JOIN] Suppressed cleanup-during-connect sentinel');
      _joinPhase = _JoinPhase.idle;
      _drainPendingGlasslessInit();
    } catch (e) {
      if (_joinSuperseded(joinRoom)) {
        return;
      }
      final msg = e.toString();
      _log.warning('[JOIN] Error: $msg');
      if (msg.contains('setRemoteDescription') && msg.contains('wrong state')) {
        _log.warning('[JOIN] SDP wrong-state error — cleaning up for retry');
      }
      await _tearDownRoomResources();
      _joinPhase = _JoinPhase.idle;
      _drainPendingGlasslessInit();
      rethrow;
    }
  }

  /// A newer join replaced [joinRoom] while this join was awaiting. The Room,
  /// [_joinPhase] and the error recovery now belong to that join: tearing
  /// "the room" down here would kill the newer Room mid-connect, and a
  /// rethrow would start a recovery that replaces it again.
  bool _joinSuperseded(Room joinRoom) {
    final superseded = _room != null && !identical(_room, joinRoom);
    if (superseded) {
      _log.warning(
        '[JOIN] Superseded by a newer join — leaving its room alone',
      );
    }
    return superseded;
  }

  /// connect() of the current or a replaced Room that has not settled yet.
  Future<void>? _inFlightConnect;

  /// Set while [_joinRoom] waits for connect(). Completed when the server ends
  /// that room first: connect() itself only fails after its media timeout.
  Completer<void>? _connectDropped;

  /// A replaced Room whose connect() is still running can finish its join
  /// after ours and kick us. Give it a short time to settle first; a later
  /// finish is cleaned up by [_disconnectOrphanRoom].
  Future<void> _awaitOrphanConnect() async {
    final pending = _inFlightConnect;
    if (pending == null) {
      return;
    }
    _log.info('[JOIN] Previous connect still in flight — waiting to settle');
    try {
      await pending.timeout(LiveKitConfig.orphanConnectSettleTimeout);
    } catch (_) {
      // Its own caller handles the error; a timeout just moves on.
    }
  }

  /// [room] was replaced while its connect() was still in flight. The SDK
  /// re-opens a closed engine inside connect(), so the join can still finish
  /// after dispose and leave a live participant with our identity that kicks
  /// the real Room (duplicateIdentity). Make it leave.
  void _disconnectOrphanRoom(Room room) {
    _log.warning(
      '[JOIN] Room replaced during connect — disconnecting the orphan',
    );
    unawaited(() async {
      try {
        await room.disconnect();
      } catch (e) {
        _log.fine('[JOIN] Orphan room disconnect (non-fatal): $e');
      }
    }());
  }

  Future<void> _enterLeavingState(
    BrilliantDevice device, {
    bool isManual = false,
  }) async {
    _log.info('[STATE] → leaving (manual: $isManual)');
    if (isManual) {
      ref
          .read(backgroundSessionCoordinatorProvider.notifier)
          .setManualDisconnect();
    }
    _bumpSessionGeneration();
    _pendingSoftRejoinAfterVasLoad = false;
    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;
    _cancelDeviceConnectionListener();
    _leavingDueToBle = !isManual;
    if (isManual) {
      _rejoinPolicy.reset();
      _clearPendingChatResend(reason: 'manual leave');
    }
    _joinPhase = _JoinPhase.leaving;
    state = state.copyWith(
      sessionPhase: SessionPhase.leaving,
      manuallyDisconnected: isManual,
    );

    // Reset all overlay/game state on every session tear-down so no stale
    // encounter / genesis / mini-app survives a BLE drop + reconnect.
    _resetOverlayStates();

    try {
      await _tearDownCaptureSession(device);
    } catch (e) {
      _log.warning('[LEAVING] Error stopping streaming: $e');
    }

    if (!_leavingDueToBle) {
      try {
        await ref.read(displayControllerProvider.notifier).enterLeavingState();
      } catch (e) {
        _log.fine('[LEAVING] enterLeavingState error (non-fatal): $e');
      }
    }

    try {
      await _leaveRoom();
      // Battery optimisation: after a full BLE disconnect, stop the native
      // TTS engine. Fire-and-forget — the native side returns
      // immediately and performs a deferred teardown off the critical path.
      // Not called on manual disconnect (user tapped "disconnect") so a quick
      // reconnect still finds a warm audio session.
      if (_leavingDueToBle && ref.mounted) {
        unawaited(
          ref.read(ttsAudioServiceProvider.notifier).teardownNativePlayback(),
        );
      }
      await _enterIdleState(device);
    } catch (e) {
      _log.warning('[LEAVING] Error: $e');
      try {
        await _enterIdleState(device);
      } catch (err) {
        _log.warning('[LEAVING] Error entering idle: $err');
      }
    } finally {
      _leavingDueToBle = false;
      _joinPhase = _JoinPhase.idle;
      _drainPendingGlasslessInit();
    }
  }

  /// Retries a glassless init that was deferred while join/leave was in flight.
  void _drainPendingGlasslessInit() {
    if (!_pendingGlasslessInit || !ref.mounted) {
      return;
    }
    if (_joinPhase != _JoinPhase.idle) {
      return;
    }
    if (!ref.read(glasslessModeNotifierProvider)) {
      _pendingGlasslessInit = false;
      return;
    }
    if (state.device == null &&
        state.roomStatus == RoomConnectionStatus.connected) {
      // The start that was waiting asked for a Phone session; one is up.
      // Replaying it would tear that session down and join again.
      _pendingGlasslessInit = false;
      _log.info('[GLASSLESS] Pending init dropped — Phone session already up');
      return;
    }
    _log.info('[GLASSLESS] Draining pending initializeGlassless');
    _pendingGlasslessInit = false;
    unawaited(initializeGlassless());
  }

  Future<void> _leaveRoom() async {
    _log.info('[LEAVE] Leaving room');
    if (!ref.mounted) {
      _log.info('[LEAVE] Not mounted — skipping');
      return;
    }
    _commitCurrentUtterance();
    await _tearDownRoomResources();
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.disconnected,
      agent: null,
    );
    _log.info('[LEAVE] Done');
  }

  // ===========================================================================
  // Shared teardown — single source of truth for room cleanup
  // ===========================================================================

  Future<void> _tearDownRoomResources({
    bool preserveVoiceSession = false,
  }) async {
    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;
    if (preserveVoiceSession) {
      // Keep the audio session active so background WW / soft-rejoin stay alive.
      _voiceHoldPreservedForSoftRejoin = true;
      unawaited(LiveKitNativeAudioSession.ensureVoiceSessionActive());
      _log.info(
        '[TEARDOWN] Preserving voice session for soft auto-rejoin keepalive',
      );
    } else {
      _voiceHoldPreservedForSoftRejoin = false;
      unawaited(
        LiveKitNativeAudioSession.releaseVoiceSession(
          reason: 'livekit_teardown',
        ),
      );
    }
    final teardownGen = _sessionGeneration;
    _cancelDeviceConnectionListener();
    try {
      ref
          .read(agentRpcClientProvider.notifier)
          .invalidateAttention(reason: 'teardown');
    } catch (e) {
      _log.fine('[TEARDOWN] invalidateAttention (non-fatal): $e');
    }
    try {
      ref.read(capturedSpeechPublisherProvider).resetSession();
    } catch (_) {}

    // Dispose LiveKit RPC tools
    try {
      ref.read(livekitToolsControllerProvider.notifier).disposeForRoom();
    } catch (e) {
      _log.warning('[TEARDOWN] Error disposing LiveKit RPC tools: $e');
    }

    // Unregister text-stream handlers (transcription via adapter.dispose)
    await _disposeTranscriptionAdapter();
    _room?.unregisterTextStreamHandler(LiveKitConfig.chatTopic);
    _room?.unregisterTextStreamHandler(LiveKitConfig.noaEventTopic);
    _room?.unregisterTextStreamHandler(CloudNoteMessage.topic);
    _room?.unregisterTextStreamHandler(GlinerelConversationWire.replyIdTopic);
    // Unregister byte-stream handlers
    _room?.unregisterByteStreamHandler(LiveKitConfig.sessionTopic);

    // Unsubscribe agent audio track
    try {
      await state.agent?.audioPublication?.unsubscribe();
    } catch (e) {
      _log.warning('[TEARDOWN] Error unsubscribing agent audio track: $e');
    }
    // The agent belongs to this Room; the next join registers it afresh.
    await _cancelAgentEventsSubscription();
    if (state.agent != null) {
      state = state.copyWith(agent: null);
    }

    // Cancel event listeners
    _detachRoomConnectionStateBackup();
    _roomListener?.listeners.forEach((l) => l.cancel());
    _roomListener = null;

    // Disconnect
    if (_room?.connectionState != ConnectionState.disconnected && ref.mounted) {
      try {
        await _room?.disconnect();
      } catch (e) {
        _log.fine('[TEARDOWN] Disconnect error (non-fatal): $e');
      }
    }

    // Dispose room object
    try {
      _room?.dispose();
    } catch (_) {}
    _room = null;

    // Reject the connection completer with a sentinel so isCompleted flips;
    // its future is ignored at creation, so this never reaches Crashlytics.
    if (_connectionCompleter != null && !_connectionCompleter!.isCompleted) {
      _connectionCompleter!.completeError(const _SessionCleanupException());
    }
    _connectionCompleter = null;

    // Reset room-readiness flags
    _roomFullyConnected = false;
    _transcriptionReady = false;
    _roomReadyCompleter = null;

    // Cancel audio & photo subscriptions and buffers
    _audioSubscription?.cancel();
    _audioSubscription = null;
    _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    await _stopPhoneMicStreaming();
    _photoSubscription?.cancel();
    _photoSubscription = null;
    _photoTimer?.cancel();
    _audioBuffer.clear();

    // Flush & end transcription session
    _commitCurrentUtterance();
    await _persistPendingTranscriptChunks();
    if (_sessionId != null) {
      try {
        await _userPrefs.endLkSession(_sessionId!);
      } catch (_) {}
      _sessionId = null;
      _sessionStart = null;
    }

    _log.fine('[TEARDOWN] Complete');

    // One VIC teardown per session generation (overlapping leave paths are common).
    if (ref.mounted && _lastTornDownSessionGen != teardownGen) {
      _lastTornDownSessionGen = teardownGen;
      try {
        await ref
            .read(voiceInteractionCoordinatorProvider.notifier)
            .localTeardownForReason(LocalTeardownReason.liveKitSessionEnd);
      } catch (e) {
        _log.warning('[TEARDOWN] VIC local teardown (non-fatal): $e');
      }
      try {
        ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
      } catch (e) {
        _log.fine('[TEARDOWN] Enrollment cancel (non-fatal): $e');
      }
      if (ref.mounted) {
        try {
          ref.read(conversationCoordinatorProvider.notifier).reset();
        } catch (e) {
          _log.fine('[TEARDOWN] Conversation reset (non-fatal): $e');
        }
      }
    }
  }

  // Kept for external callers that expect _tearDownRoomAndMarkDisconnected by name
  // ignore: unused_element
  Future<void> _tearDownRoomAndMarkDisconnected() async {
    if (!ref.mounted) {
      _log.info('[CLEANUP] Not mounted — skipping');
      return;
    }
    await _tearDownRoomResources();
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.disconnected,
      agent: null,
      isTranscriptionEnabled: false,
    );
    _log.info('[CLEANUP] Done');
  }

  /// Full session reset: tears down room + resets all join-phase flags.
  Future<void> _fullSessionReset({bool unloadModels = true}) async {
    _bumpSessionGeneration();
    _cancelDeviceConnectionListener();

    // Force-clear the overlay mic gate so a disconnect mid-overlay never
    // permanently blocks audio on the next session.
    if (ref.mounted) {
      ref.read(micMutingServiceProvider.notifier).resetOverlayGate();
      // Also reset all overlay/game state — the same cleanup _enterLeavingState
      // performs, but guarded for cases where BLE drops without a clean leave
      // (e.g. Halo firmware crash, iOS link-supervision-timeout).
      _resetOverlayStates();
    }

    // Profile pref reconnect (agent / voice / language) calls [initialize]
    // without [_enterLeavingState]. Without this, [_captureSessionStarted] stays true
    // and [_startCaptureSession] skips Halo mic + VAS re-attach entirely.
    _captureSessionStarted = false;
    _captureStopped = false;

    final resetDevice = state.device;
    if (resetDevice != null && ref.mounted) {
      try {
        // Soft rejoin (unloadModels=false): keep mic/VAS + in-flight Halo TTS.
        final soft = !unloadModels && VasCapability.isSupported(resetDevice);
        await _tearDownCaptureSession(
          resetDevice,
          unloadModels: unloadModels,
          preserveDisplay: soft,
          preserveMicListening: soft,
        );
      } catch (e) {
        _log.warning(
          '[SESSION_RESET] leaveVoiceSession during full reset (non-fatal): $e',
        );
      }
    }

    try {
      await _tearDownRoomResources();
    } catch (_) {}
    _joinPhase = _JoinPhase.idle;
    _connectionCompleter = null;
    _roomListener = null;
    _room = null;
    _vasModelLoadFuture = null;
  }

  /// Unconditionally resets all overlay and game state that might have been
  /// active when BLE dropped.
  ///
  /// Called from both [_enterLeavingState] (clean disconnect path) and
  /// [_fullSessionReset] (crash / force-reset path) so the following cannot
  /// survive a BLE drop + reconnect:
  ///   • Active PvE/PvP encounter → [EncounterController.exitEncounter]
  ///   • Genesis questionnaire overlay → [ChatOverlayNotifier.collapseOverlay]
  ///   • Running mini-app (program) → [SimpleExecutionStateNotifier.stopExecution]
  ///
  /// Each call is individually try/caught — a failure in one should never
  /// prevent the others from running.
  void _resetOverlayStates() {
    if (!ref.mounted) {
      return;
    }

    // ── 1. Encounter (PvE / PvP) ─────────────────────────────────────────────
    try {
      final encounter = ref.read(encounterControllerProvider);
      if (encounter.status != EncounterStatus.idle) {
        _log.info('[BLE_RESET] Encounter active on BLE drop — force-exiting');
        ref.read(encounterControllerProvider.notifier).exitEncounter();
      }
    } catch (e) {
      _log.warning('[BLE_RESET] Failed to exit encounter: $e');
    }

    // ── 2. Genesis questionnaire overlay ─────────────────────────────────────
    try {
      final overlay = ref.read(chatOverlayNotifierProvider);
      if (overlay.showingQuestionnaire) {
        _log.info(
          '[BLE_RESET] Genesis questionnaire open on BLE drop — collapsing',
        );
        ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
      }
    } catch (e) {
      _log.warning('[BLE_RESET] Failed to collapse genesis overlay: $e');
    }

    // ── 3. Running mini-app / program execution ───────────────────────────────
    try {
      final execState = ref.read(simpleExecutionStateNotifierProvider);
      if (execState.isRunning) {
        _log.info(
          '[BLE_RESET] Mini-app running on BLE drop — stopping execution',
        );
        ref.read(simpleExecutionStateNotifierProvider.notifier).stopExecution();
      }
    } catch (e) {
      _log.warning('[BLE_RESET] Failed to stop mini-app execution: $e');
    }
  }

  // ===========================================================================
  // VAS model loading (Phase-2 async)
  // ===========================================================================

  /// Loads voice + vision (Halo) in one shot after LiveKit room is connected.
  Future<void> _awaitVasModelLoading() {
    return _vasModelLoadFuture ??= _runVasModelLoading();
  }

  Future<void> _runVasModelLoading() async {
    final loadGen = _sessionGeneration;

    _log.info('[VAS_LOAD] Starting — mode=${state.voiceSessionMode.name}');

    var loadSucceeded = false;
    var visionPrepHeld = false;
    var pausedForConnect = false;
    var abortedByGuard = false;

    try {
      final registry = ref.read(modelRegistryProvider.notifier);
      // Yield so [VoiceActivityService.build] finishes before LK join reads VAS.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      if (!_isSessionGenCurrent(loadGen) || !ref.mounted) {
        abortedByGuard = true;
        return;
      }
      // Prime provider build before reading .notifier during model load.
      ref.read(voiceActivityServiceProvider);
      if (!_isSessionGenCurrent(loadGen) || !ref.mounted) {
        abortedByGuard = true;
        return;
      }
      final vas = ref.read(voiceActivityServiceProvider.notifier);
      final btStatus = ref.read(bluetoothStatusProvider.notifier);
      final prefetchCoordinator = ref.read(modelPrefetchCoordinatorProvider);
      final prefetchCheckpoint = prefetchCoordinator.checkpoint;
      final sessionCoordinator = ref.read(vasSessionModelCoordinatorProvider);
      final phoneMode = ref.read(glasslessModeNotifierProvider);

      // Soft Halo↔Phone mic rebind must NOT cancel model load — only session
      // generation / unmount abort. Mode switch keeps the LiveKit room.
      bool shouldAbort() {
        final abort = !_isSessionGenCurrent(loadGen) || !ref.mounted;
        if (abort) {
          abortedByGuard = true;
        }
        return abort;
      }

      final sessionMode = state.voiceSessionMode;
      final sessionBehavior = _sessionBehavior;
      final speechOnDevice = sessionBehavior.requiresSpeechModels;
      // Halo + caption tier, fullOnDevice or own key. Hybrid/Phone: no VLM.
      final includeVision =
          SessionConnectModelGate.shouldIncludeVisionOnConnect(
            glasslessPhone: phoneMode,
            mode: sessionMode,
          );

      if (!includeVision) {
        prefetchCheckpoint.markVisionModelsSessionSkipped(
          reason: phoneMode
              ? 'phone/glassless connect load'
              : 'non-fullOnDevice / caption off ($sessionMode)',
        );
      } else {
        prefetchCheckpoint.clearVisionSessionSkips();
      }

      sessionCoordinator.startSessionLoadIfNeeded();
      await sessionCoordinator.awaitSessionLoad();

      if (shouldAbort()) {
        return;
      }

      var sessionModelsReady = SessionConnectModelGate.isVoicePipelineReady(
        ref.read(modelRegistryProvider),
        sessionMode,
        includeVision: includeVision,
      );

      void showOnHalo(String text) {
        if (!ref.mounted) {
          return;
        }
        ref
            .read(displayControllerProvider.notifier)
            .sendPersistentText(text)
            .catchError((_) {});
      }

      bool connectUiStillNeeded() {
        if (!ref.mounted) {
          return false;
        }
        // VLM step counts as ready once on disk, but voice waits for it.
        if (visionPrepHeld) {
          return true;
        }
        return !SessionConnectModelGate.isVoicePipelineReady(
          ref.read(modelRegistryProvider),
          sessionMode,
          includeVision: includeVision,
        );
      }

      // Connect chrome — Halo includes VLM so user waits knowingly before speak.
      final progress = VasModelLoadProgress(
        onPhase: (overall, phase, halo) {
          showOnHalo(halo);
          if (!ref.mounted || phoneMode || !connectUiStillNeeded()) {
            return;
          }
          final bt = ref.read(bluetoothStatusProvider.notifier);
          if (ref.read(bluetoothStatusProvider).displayState !=
              ModalDisplayState.aiModelLoading) {
            bt.setState(ModalDisplayState.aiModelLoading);
          }
          bt.setProgress(overall.clamp(0.0, 0.99), phase);
        },
        onActiveModel: (_, base, slice) {
          if (!ref.mounted || phoneMode || !connectUiStillNeeded()) {
            return;
          }
          final registryNow = ref.read(modelRegistryProvider);
          final label = SessionConnectModelGate.connectUiPhaseLabel(
            registryNow,
            sessionMode,
            includeVision: includeVision,
          );
          final progressNow = SessionConnectModelGate.connectUiProgress(
            registryNow,
            sessionMode,
            includeVision: includeVision,
          );
          final bt = ref.read(bluetoothStatusProvider.notifier);
          if (ref.read(bluetoothStatusProvider).displayState !=
              ModalDisplayState.aiModelLoading) {
            bt.setState(ModalDisplayState.aiModelLoading);
          }
          bt.setProgress(progressNow, label);
        },
      );

      var inferenceWasSuspended = false;

      if (!sessionModelsReady) {
        if (!phoneMode &&
            ref.read(bluetoothStatusProvider).displayState !=
                ModalDisplayState.aiModelLoading) {
          final registryNow = ref.read(modelRegistryProvider);
          btStatus
            ..setState(ModalDisplayState.aiModelLoading)
            ..setProgress(
              SessionConnectModelGate.connectUiProgress(
                registryNow,
                sessionMode,
                includeVision: includeVision,
              ),
              SessionConnectModelGate.connectUiPhaseLabel(
                registryNow,
                sessionMode,
                includeVision: includeVision,
              ),
            );
        }

        prefetchCoordinator.pauseForConnectLoad();
        pausedForConnect = true;
        inferenceWasSuspended = true;
        _readyNotificationOwed = true;
        vas.suspendInference();
        _log.info(
          '[VAS_LOAD] Inference suspended — loading session models before voice pipeline',
        );

        if (prefetchCheckpoint.isPrefetchCompleteForCurrentRevision) {
          _log.info(
            '[VAS_LOAD] Disk prefetch complete — connect load should be mostly init',
          );
        } else {
          final resume = prefetchCheckpoint.firstModelNeedingPrefetch();
          _log.info(
            '[VAS_LOAD] Prefetch incomplete — resuming downloads from ${resume ?? "vad"}',
          );
        }

        if (includeVision && VisionPipelineConfig.captionEnabled) {
          // Voice is held until vision is started + parked: keep the loading
          // UI up even though the registry counts a disk-cached VLM as ready.
          visionPrepHeld = true;
          ref
              .read(imageSceneGateServiceProvider.notifier)
              .setConnectVisionPrep(true);
        }

        await VasModelLoadSequence.run(
          registry: registry,
          mode: VasModelLoadMode.connect,
          checkpoint: prefetchCheckpoint,
          logTag: 'VAS_LOAD',
          progress: progress,
          // Halo: one VLM start+park during connect (SDK VisionMonitor.boot).
          // Capture/enroll are voice-gated; park never re-ensures.
          includeVlmWarmCache:
              includeVision && VisionPipelineConfig.captionEnabled,
          skipVlmEncoder: phoneMode,
          speechOnDevice: speechOnDevice,
          shouldAbort: shouldAbort,
          // Enroll after TTS Ready once voice models are up (not VLM).
          onWhileTtsLoading: () async {
            if (shouldAbort()) {
              return;
            }
            // SDK: enroll after voice models; vision soft-fails separately.
            // Do not wait on VLM before calibration UI.
            if (!SessionConnectModelGate.isVoicePipelineReady(
              ref.read(modelRegistryProvider),
              sessionMode,
              includeVision: false,
            )) {
              _log.info(
                '[VAS_LOAD] Defer speaker enrollment until voice '
                'pipeline is ready (post-load gate)',
              );
              return;
            }
            final enrollDevice =
                state.device ??
                ref.read(bluetoothControllerProvider).connectedDevice;
            final glasslessEnabled = ref.read(glasslessModeNotifierProvider);
            final glasslessPhone =
                phoneMode &&
                enrollDevice == null &&
                glasslessEnabled &&
                state.roomStatus == RoomConnectionStatus.connected;
            if (enrollDevice == null && !glasslessPhone) {
              _log.warning(
                '[VAS_LOAD] Post-TTS enrollment deferred — no device yet '
                '(mandatory post-load gate will retry)',
              );
              return;
            }
            // Both platforms: runs after TTS Ready (Android: after the
            // listening NPU layout), so the Whisper↔TTS swap is settled.
            _log.info('[VAS_LOAD] Speaker enrollment after voice Ready');
            await ref
                .read(speakerEnrollmentGateProvider.notifier)
                .awaitComplete(enrollDevice);
          },
        );

        // Halo+full: VLM disk required if not cached; NPU warm not required.
        sessionModelsReady = SessionConnectModelGate.isVoicePipelineReady(
          ref.read(modelRegistryProvider),
          sessionMode,
          includeVision: includeVision,
        );
      } else {
        _log.info(
          '[VAS_LOAD] Session voice models resident — voice gate clear',
        );
        // Voice came up before connect (Home session load), so the branch
        // above never held voice for vision. Hold it now while CLIP + Gemma
        // start and park — otherwise their first start (a compile, up to
        // minutes) lands in the idle embed drain, mid session.
        if (includeVision &&
            VisionPipelineConfig.captionEnabled &&
            ref.read(imageSceneGateServiceProvider.notifier).needsConnectPrep) {
          prefetchCoordinator.pauseForConnectLoad();
          pausedForConnect = true;
          inferenceWasSuspended = true;
          vas.suspendInference();
          visionPrepHeld = true;
          ref
              .read(imageSceneGateServiceProvider.notifier)
              .setConnectVisionPrep(true);
          if (!phoneMode) {
            btStatus
              ..setState(ModalDisplayState.aiModelLoading)
              ..setProgress(0.99, 'Preparing Vision...');
          }
          _log.info(
            '[VAS_LOAD] Voice resident but vision not prepared — holding '
            'voice for CLIP/Gemma start + park',
          );
        }
      }

      sessionModelsReady = SessionConnectModelGate.isVoicePipelineReady(
        ref.read(modelRegistryProvider),
        sessionMode,
        includeVision: includeVision,
      );

      if (shouldAbort()) {
        return;
      }

      if (!sessionModelsReady) {
        _log.warning(
          '[VAS_LOAD] Session voice models not ready — blocking voice pipeline',
        );
        if (pausedForConnect) {
          prefetchCoordinator.resumeAfterConnectLoad();
        }
        return;
      }

      if (speechOnDevice) {
        if (!registry.statusOf(ModelId.tts).isReady) {
          _log.warning(
            '[VAS_LOAD] TTS not ready after connect load — re-ensuring session',
          );
          await registry.ensureReady(ModelId.tts);
        }

        if (!registry.statusOf(ModelId.tts).isReady) {
          _log.severe(
            '[VAS_LOAD] TTS still not ready after connect load — encounter TTS may fail',
          );
        } else {
          final vlmAlreadyCached = prefetchCheckpoint.isModelDiskCached(
            ModelId.vlm,
          );
          await prefetchCheckpoint.markAllVasModelsDiskCached(
            includeVlm: !phoneMode && vlmAlreadyCached,
          );
          _log.info(
            '[VAS_LOAD] Session models disk-cached — prefetch will not invalidate',
          );
        }
      }

      // Before voice resumes: CLIP + Gemma start (compile if needed) and Gemma
      // parks, so no heavy vision start lands mid conversation. VLM was
      // started + parked by the connect load above.
      if (inferenceWasSuspended &&
          includeVision &&
          VisionPipelineConfig.captionEnabled &&
          !shouldAbort()) {
        final bt = ref.read(bluetoothStatusProvider);
        if (bt.displayState == ModalDisplayState.aiModelLoading) {
          ref
              .read(bluetoothStatusProvider.notifier)
              .setProgress(0.99, SessionConnectModelGate.visionPrepLabel);
        }
        await ref
            .read(imageSceneGateServiceProvider.notifier)
            .prepareForConnect();
      }
      if (visionPrepHeld && ref.mounted) {
        visionPrepHeld = false;
        ref
            .read(imageSceneGateServiceProvider.notifier)
            .setConnectVisionPrep(false);
      }

      if (inferenceWasSuspended) {
        if (shouldAbort()) {
          return;
        }
        if (state.roomStatus != RoomConnectionStatus.connected) {
          if (_liveKitPausedForCharging) {
            _log.info(
              '[VAS_LOAD] Models ready, room gone — charging pause, skip rejoin',
            );
            if (pausedForConnect) {
              prefetchCoordinator.resumeAfterConnectLoad();
              pausedForConnect = false;
            }
            loadSucceeded = true;
            return;
          }
          _log.info(
            '[VAS_LOAD] Models ready but LiveKit room gone — '
            'scheduling soft rejoin (keep models)',
          );
          _pendingSoftRejoinAfterVasLoad = true;
          _ensureAiModelLoadingUiDuringConnectRejoin();
          if (pausedForConnect) {
            prefetchCoordinator.resumeAfterConnectLoad();
            pausedForConnect = false;
          }
          loadSucceeded = true;
          _scheduleSoftRejoinAfterConnectLoad(reason: 'vas_load_room_gone');
          return;
        }
        vas.resumeInference(force: true);
        _log.info('[VAS_LOAD] Voice models ready — inference resumed');
      } else {
        _log.info('[VAS_LOAD] All voice models ready — inference stayed live');
      }

      if (shouldAbort()) {
        return;
      }

      await vas.preloadModels();
      _log.info(
        '[VAS_LOAD] VAS phase → ready (start() will now accept device)',
      );

      if (shouldAbort()) {
        return;
      }

      final device = GlasslessSessionIdentity.resolveVasLoadDevice(
        phoneMode: phoneMode,
        liveKitDevice: state.device,
        bluetoothConnectedDevice: ref
            .read(bluetoothControllerProvider)
            .connectedDevice,
      );
      final glasslessPhoneSession =
          GlasslessSessionIdentity.isGlasslessPhoneSession(
            phoneMode: phoneMode,
            device: device,
          );

      // Listening modes: wait for speaker enrollment before capture.
      if (!_liveKitPausedForCharging) {
        final glasslessEnabled = ref.read(glasslessModeNotifierProvider);
        final canEnrollGlassless =
            glasslessPhoneSession &&
            glasslessEnabled &&
            state.roomStatus == RoomConnectionStatus.connected;
        if (device != null || canEnrollGlassless) {
          _log.info('[VAS_LOAD] Mandatory speaker enrollment check');
          await ref
              .read(speakerEnrollmentGateProvider.notifier)
              .awaitComplete(device);
          if (shouldAbort()) {
            return;
          }
          if (!ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
            _log.warning(
              '[VAS_LOAD] Enrollment not settled — capture deferred',
            );
            if (pausedForConnect) {
              prefetchCoordinator.resumeAfterConnectLoad();
            }
            return;
          }
          // Enrolled is not enough — require resident speaker-id model too.
          if (!await _ensureSpeakerIdGatingReadyForCapture()) {
            _log.warning(
              '[VAS_LOAD] Speaker ID not gating-ready after enroll — '
              'scheduling delayed capture resume',
            );
            unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
            if (pausedForConnect) {
              prefetchCoordinator.resumeAfterConnectLoad();
            }
            return;
          }
        } else {
          _log.warning(
            '[VAS_LOAD] Cannot run enrollment yet — '
            'device=${device != null} glasslessSession=$glasslessPhoneSession '
            'glasslessEnabled=$glasslessEnabled room=${state.roomStatus}; '
            'capture deferred until device/mode/room is ready',
          );
        }
      }

      // Agents may have joined during model load / enrollment after VAS
      // early-completed the join completer — pick them up before capture/RPC.
      await _syncAgentParticipantFromRoom();

      if (_liveKitPausedForCharging) {
        _log.info(
          '[VAS_LOAD] Charging pause — room live, skip enrollment/capture',
        );
      } else if (device != null) {
        final registryNow = ref.read(modelRegistryProvider);
        // Disk download if missing; skip NPU wait when VLM already cached.
        final pipelineReady = SessionConnectModelGate.isVoicePipelineReady(
          registryNow,
          sessionMode,
          includeVision: includeVision,
        );
        if (pipelineReady) {
          await _enterCaptureAfterModelLoad(device);
          if (ref.mounted && _isSessionGenCurrent(loadGen)) {
            ref
                .read(voiceActivityServiceProvider.notifier)
                .scheduleCapturingListeningGuard(reason: 'vas_load_complete');
            ref.read(standbyCoordinatorProvider.notifier).onNoaConnected();
          }
        } else {
          _log.warning(
            '[VAS_LOAD] Voice session models not ready — capture deferred '
            '(skip listening guard until ready)',
          );
          unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
        }
      } else if (glasslessPhoneSession) {
        final glasslessEnabled = ref.read(glasslessModeNotifierProvider);
        if (glasslessEnabled &&
            state.roomStatus == RoomConnectionStatus.connected) {
          _log.info('[VAS_LOAD] Glassless mode — starting phone mic');
          try {
            if (!SessionConnectModelGate.isVoicePipelineReady(
              ref.read(modelRegistryProvider),
              sessionMode,
              includeVision: includeVision,
            )) {
              _log.warning(
                '[VAS_LOAD] Glassless — models not ready; scheduling delayed '
                'enroll/mic resume',
              );
              unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
              return;
            }
            if (!await _ensureSpeakerIdGatingReadyForCapture()) {
              _log.warning(
                '[VAS_LOAD] Glassless — speaker ID not gating-ready; '
                'scheduling delayed enroll/mic resume',
              );
              unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
              return;
            }
            if (shouldAbort()) {
              return;
            }
            state = state.copyWith(sessionPhase: SessionPhase.capturing);
            await _startPhoneMicStreaming();
            _scheduleVasListeningAgentConfig(initialDelay: Duration.zero);
            if (ref.mounted && _isSessionGenCurrent(loadGen)) {
              ref
                  .read(voiceActivityServiceProvider.notifier)
                  .scheduleCapturingListeningGuard(
                    reason: 'vas_load_glassless_complete',
                  );
            }
          } catch (e) {
            _log.warning(
              '[VAS_LOAD] Glassless mic restart failed (non-fatal): $e',
            );
            unawaited(resumeCaptureAfterSpeakerEnrollment(delayed: true));
          }
        }
      } else {
        _log.warning(
          '[VAS_LOAD] Device ref missing after model load — '
          'capture will resume on BLE reconnect',
        );
      }

      if (!ref.mounted) {
        return;
      }

      // Never mark connected until enrollment settled (hybrid + full).
      if (!ref.read(speakerIdNotifierProvider.notifier).isEnrolled) {
        _log.warning(
          '[VAS_LOAD] Skipping connected modal — enrollment still required',
        );
        return;
      }

      btStatus.setState(
        glasslessPhoneSession
            ? ModalDisplayState.idle
            : ModalDisplayState.connected,
      );

      // Only after a real model load — not on every LiveKit soft rejoin.
      if (_readyNotificationOwed) {
        _readyNotificationOwed = false;
        unawaited(
          LocalNotificationService.cancelNotification(
            LocalNotificationService.readyNotificationId,
          ).then((_) {
            return LocalNotificationService.showNotification(
              id: LocalNotificationService.readyNotificationId,
              title: 'Noa is ready 🎉',
              body: 'All AI models are loaded. Say Hey Noa to get started!',
            );
          }),
        );
      } else {
        _log.info('[VAS_LOAD] Models were resident — skip ready notification');
      }

      loadSucceeded = true;
    } catch (e, st) {
      abortedByGuard = true;
      _log.warning('[VAS_LOAD] Model load error (non-fatal): $e', e, st);
    } finally {
      if (visionPrepHeld && ref.mounted) {
        ref
            .read(imageSceneGateServiceProvider.notifier)
            .setConnectVisionPrep(false);
      }
      if (pausedForConnect && ref.mounted) {
        ref.read(modelPrefetchCoordinatorProvider).resumeAfterConnectLoad();
      }
      if (ref.mounted) {
        ref.read(modelPrefetchCoordinatorProvider).startPrefetchIfNeeded();
      }
      if (!loadSucceeded && abortedByGuard && ref.mounted) {
        clearStuckAiModelLoadingUi(ref);
      }
      final pendingRejoin = _pendingSoftRejoinAfterVasLoad;
      _vasModelLoadFuture = null;
      // Room may have dropped mid-download; load finished → soft rejoin now.
      if (pendingRejoin &&
          ref.mounted &&
          !state.manuallyDisconnected &&
          !_liveKitPausedForCharging &&
          state.roomStatus != RoomConnectionStatus.connected) {
        if (ref.read(glasslessModeNotifierProvider)) {
          _scheduleGlasslessSoftRejoin(
            reason: 'vas_load_finally_pending_phone',
          );
        } else if (state.device != null) {
          _ensureAiModelLoadingUiDuringConnectRejoin();
          _scheduleSoftRejoinAfterConnectLoad(
            reason: 'vas_load_finally_pending',
          );
        }
      }
    }
  }

  // ===========================================================================
  // Room-ready polling
  // ===========================================================================

  void _signalRoomReadyIfNeeded() {
    if (!_roomFullyConnected || !_transcriptionReady) {
      return;
    }
    final completer = _roomReadyCompleter;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  // ignore: unused_element
  Future<bool> _waitUntilRoomReady({
    Duration timeout = const Duration(seconds: 2),
  }) async {
    if (_room?.connectionState == ConnectionState.connected &&
        _roomFullyConnected &&
        _transcriptionReady) {
      return true;
    }
    final completer = _roomReadyCompleter ??= Completer<void>();
    try {
      await completer.future.timeout(timeout);
      return _room?.connectionState == ConnectionState.connected &&
          _roomFullyConnected &&
          _transcriptionReady;
    } on TimeoutException {
      return false;
    } finally {
      if (identical(_roomReadyCompleter, completer)) {
        _roomReadyCompleter = null;
      }
    }
  }

  Future<void> _enterCaptureAfterModelLoad(BrilliantDevice device) async {
    _log.info('[VAS_LOAD] All models done — entering capture mode');
    try {
      await _startCaptureSession(device);
    } catch (e) {
      _log.warning('[VAS_LOAD] _startCaptureSession failed (non-fatal): $e');
    }

    if (state.device != null && device.type == BrilliantDeviceType.halo) {
      final audioRoute = ref.read(audioOutputProvider);
      if (LiveKitConfig.isHaloBleAudioRoute(audioRoute) &&
          _sessionBehavior.usesCloudAgentSpeech) {
        _log.info('[AUDIO_ROUTING] Enabling Halo PCM for route: $audioRoute');
        try {
          await _attachAgentAudioDownlink();
        } catch (e) {
          _log.warning('[VAS_LOAD] PCM setup failed (non-fatal): $e');
        }
      }
      unawaited(
        _ensurePostRejoinMicAndHint(device, reason: 'vas_load_complete'),
      );
    }
    unawaited(_resendPendingChatIfAny(reason: 'capture_after_vas_load'));
  }

  /// Soft-detach Halo mic/photo IO without leaving the LiveKit room or bumping
  /// session generation (keeps in-flight VAS model load alive).
  Future<void> softDetachHaloIoKeepRoom({required String reason}) async {
    final device = state.device;
    _log.info('[MODE_REBIND] Soft-detach Halo IO ($reason) — keep room');
    _stopPeriodicPhotoCapture();
    _audioSubscription?.cancel();
    _audioSubscription = null;
    _lc3DecoderSub?.cancel();
    _lc3DecoderSub = null;
    _captureSessionStarted = false;
    _captureStopped = false;
    _cancelDeviceConnectionListener();

    if (device != null && ref.mounted) {
      try {
        await ref.read(haloDeviceBusProvider.notifier).stopListening(device);
      } catch (e) {
        _log.fine(
          '[MODE_REBIND] stopListening during soft detach (non-fatal): $e',
        );
      }
      try {
        ref.read(displayControllerProvider.notifier).setHaloMicStreaming(false);
        ref
            .read(deviceControllerProvider.notifier)
            .clearHaloSpeakerQueue(reason: 'softDetachHaloIo');
      } catch (_) {}
    }

    // Always clear Halo VAS capture ownership — even when [device] was already
    // nulled by a prior BLE-drop soft-detach. Otherwise stopGlassless() sees
    // stale _rxAudio and ignores phone-mic teardown ("Halo session active").
    if (ref.mounted) {
      try {
        await ref
            .read(voiceActivityServiceProvider.notifier)
            .stop(unloadModels: false);
      } catch (e) {
        _log.fine('[MODE_REBIND] VAS soft stop (non-fatal): $e');
      }
    }

    if (ref.mounted) {
      LiveKitNativeAudioSession.setHaloCompanionSession(false);
      state = state.copyWith(
        device: null,
        isCaptureSessionActive: false,
        isMicUplinkActive: false,
        isPhotoTimerRunning: false,
        sessionPhase: state.roomStatus == RoomConnectionStatus.connected
            ? SessionPhase.idle
            : SessionPhase.disconnected,
      );
    }
    await _syncAecHaloMicSession(haloMic: false);
  }

  // ===========================================================================
  // Device connection listener
  // ===========================================================================

  void _setupDeviceConnectionListener(BrilliantDevice device) {
    _cancelDeviceConnectionListener();
    final listenerGen = _sessionGeneration;
    _connectionStream = device.connectionState.listen(
      (event) {
        if (!_isSessionGenCurrent(listenerGen) || !ref.mounted) {
          return;
        }
        if (ref.read(glasslessModeNotifierProvider) ||
            isDeviceModeSwitchInProgress()) {
          _log.fine(
            '[DEVICE] Ignoring BLE connection event during phone/mode-switch',
          );
          return;
        }
        if (event.state == BrilliantConnectionState.connected) {
          _onBleDeviceReconnected(device);
        }
        if (event.state == BrilliantConnectionState.disconnected) {
          // Keep LiveKit room; never auto-switch to Phone. Soft-detach Halo IO
          // and wait for BLE reconnect / user Halo mode.
          if (_room?.connectionState == ConnectionState.connected) {
            _log.info(
              '[DEVICE] Halo BLE dropped — soft-detach mic, keep LiveKit room',
            );
            unawaited(
              softDetachHaloIoKeepRoom(reason: 'halo_ble_drop')
                  .catchError((Object error) {
                    _log.warning(
                      '[DEVICE] Soft detach after BLE drop failed: $error',
                    );
                  }),
            );
          } else {
            state = state.copyWith(
              sessionPhase: SessionPhase.disconnected,
              device: null,
              isCaptureSessionActive: false,
              isMicUplinkActive: false,
            );
          }
        }
      },
      onError: (error, stack) {
        _log.fine('[DEVICE] Connection stream error (ignored): $error');
      },
      cancelOnError: false,
    );
  }

  void _onBleDeviceReconnected(BrilliantDevice device) {
    if (!ref.mounted) {
      return;
    }
    if (_joinPhase == _JoinPhase.joining || _joinPhase == _JoinPhase.leaving) {
      return;
    }
    if (state.manuallyDisconnected) {
      return;
    }

    final roomLive =
        _room != null && _room!.connectionState == ConnectionState.connected;
    if (!roomLive) {
      return;
    }

    final needsCapture =
        state.sessionPhase != SessionPhase.capturing &&
        state.sessionPhase != SessionPhase.conversing;

    if (state.device == null) {
      _log.info('[DEVICE] BLE reconnected — restoring device ref for LiveKit');
      _bindDeviceForSession(device);
    }

    if (!needsCapture) {
      return;
    }

    final reconnectMode = state.voiceSessionMode;
    final reconnectVision =
        SessionConnectModelGate.shouldIncludeVisionOnConnect(
          glasslessPhone: ref.read(glasslessModeNotifierProvider),
          mode: reconnectMode,
        );
    if (!SessionConnectModelGate.isVoicePipelineReady(
      ref.read(modelRegistryProvider),
      reconnectMode,
      includeVision: reconnectVision,
    )) {
      _log.warning(
        '[DEVICE] BLE reconnected — models not ready; capture deferred',
      );
      return;
    }

    _log.info('[DEVICE] BLE reconnected — resuming voice capture');
    unawaited(
      _enterCaptureAfterModelLoad(device).catchError((Object error) {
        _log.warning('[DEVICE] Post-reconnect capture failed: $error');
      }),
    );
  }

  // ===========================================================================
  // Participant / track event handlers
  // ===========================================================================

  /// After LiveKit ICE/media heal — no user alert; refresh Halo downlink/mic.
  Future<void> _onLiveKitSilentMediaHealed({required String reason}) async {
    if (!ref.mounted || state.manuallyDisconnected) {
      return;
    }
    _invalidateAndResyncAgentAttention(reason: 'media_heal_$reason');
    unawaited(_resendPendingChatIfAny(reason: 'media_heal_$reason'));
    final device = state.device;
    if (device == null || device.type != BrilliantDeviceType.halo) {
      return;
    }
    try {
      await _ensurePostRejoinMicAndHint(device, reason: 'media_heal_$reason');
    } catch (e) {
      _log.warning('[ROOM] Silent media heal mic/hint ($reason): $e');
    }
    try {
      _onAgentAudioTrackSubscribed();
    } catch (e) {
      _log.fine('[ROOM] Silent media heal downlink ($reason): $e');
    }
  }

  /// Drop the last `set_attention` ack and resend the intended local state.
  ///
  /// After a flap the agent may still be in the old attention; sending one
  /// RPC for the current frame avoids conversing-then-capturing races and
  /// lets [sendChatText] wait on a real ack.
  void _dropAgentAttentionAck({required String reason}) {
    if (!ref.mounted) {
      return;
    }
    try {
      ref
          .read(agentRpcClientProvider.notifier)
          .invalidateAttention(reason: reason);
    } catch (e) {
      _log.fine('[ROOM] invalidateAttention ($reason) non-fatal: $e');
    }
  }

  void _invalidateAndResyncAgentAttention({required String reason}) {
    _dropAgentAttentionAck(reason: reason);
    if (!ref.mounted) {
      return;
    }
    if (state.roomStatus != RoomConnectionStatus.connected) {
      return;
    }
    final rpc = ref.read(agentRpcClientProvider.notifier);
    if (state.sessionPhase == SessionPhase.conversing) {
      unawaited(
        rpc.setAttention(AgentAttentionState.conversing, speakOnFailure: false),
      );
    } else if (state.sessionPhase == SessionPhase.capturing) {
      unawaited(
        rpc.setAttention(AgentAttentionState.capturing, speakOnFailure: false),
      );
    }
  }

  void _handleRoomDisconnected(RoomDisconnectedEvent event) async {
    _log.info('[ROOM] Disconnected. Reason: ${event.reason}');
    _backupDisconnectTimer?.cancel();
    _backupDisconnectTimer = null;
    _rejoinPolicy.noteDrop(event.reason, DateTime.now());
    _notePendingChatRoomDropped();

    // Auto-rejoin usually follows; a real teardown still fully stops later.
    if (state.isPhotoTimerRunning) {
      _stopPeriodicPhotoCapture(keepVisionWarm: true);
    }

    final isConnected = ref.read(isConnectedProvider);
    state = state.copyWith(
      roomStatus: isConnected
          ? RoomConnectionStatus.disconnected
          : RoomConnectionStatus.noInternet,
    );

    if (_liveKitPausedForCharging) {
      _log.info(
        '[ROOM] Charging pause — skip BLE leaveVoiceSession and display rejoin',
      );
      try {
        await _tearDownRoomResources();
      } catch (e) {
        _log.fine('[ROOM] Charging-pause teardown (non-fatal): $e');
      }
      _dropToIdleAfterRoomTeardown();
      if (_joinPhase == _JoinPhase.leaving) {
        _joinPhase = _JoinPhase.idle;
      }

      final stillPlugged = ref.read(deviceControllerProvider).isCharging;
      if (!stillPlugged &&
          !_chargingRoomRejoinInFlight &&
          !state.manuallyDisconnected &&
          !ref.read(glasslessModeNotifierProvider) &&
          state.device != null &&
          ref.mounted) {
        _log.info('[ROOM] Charging pause + unplugged — room-only rejoin');
        unawaited(rejoinLiveKitRoomAfterCharging());
      }
      return;
    }

    // Mid-connect model load keeps _joinPhase=joining — previously that
    // blocked soft rejoin, so TTS kept downloading while the room stayed dead.
    final midConnectVasLoad =
        _joinPhase == _JoinPhase.joining && _vasModelLoadFuture != null;
    final phoneMode = ref.read(glasslessModeNotifierProvider);
    // duplicateIdentity kicks back off and then stop; see LiveKitRejoinPolicy.
    final firstDecision = _rejoinPolicy.decide(DateTime.now());
    final policyAllowsRejoin = firstDecision.allowsRejoin;
    // The server ended the room we are still connecting to (e.g. the previous
    // agent deleting the same-named room on its way out).
    final connectDropped = _connectDropped;
    final droppedDuringConnect =
        connectDropped != null &&
        !connectDropped.isCompleted &&
        _joinPhase == _JoinPhase.joining &&
        !midConnectVasLoad &&
        firstDecision.action == LiveKitRejoinAction.rejoinWithFreshToken;
    // Halo-only: needs a bound BLE device. Phone mode uses glassless rejoin.
    final willAutoRejoin =
        policyAllowsRejoin &&
        !phoneMode &&
        (_joinPhase == _JoinPhase.idle ||
            midConnectVasLoad ||
            droppedDuringConnect) &&
        !state.manuallyDisconnected &&
        state.device != null &&
        ref.mounted;
    final willGlasslessRejoin =
        policyAllowsRejoin &&
        phoneMode &&
        (_joinPhase == _JoinPhase.idle ||
            midConnectVasLoad ||
            droppedDuringConnect) &&
        !state.manuallyDisconnected &&
        ref.mounted;

    _softRejoinIntended = willAutoRejoin || willGlasslessRejoin;
    if (droppedDuringConnect && _softRejoinIntended) {
      // End the dead connect now; the rejoin below takes over.
      connectDropped.complete();
    }
    if (state.device != null) {
      // Soft-stop when we will rejoin with BLE still up — keep models + mic so
      // wake-word stays live in pocket while LiveKit reconnects.
      final softRejoin =
          willAutoRejoin && VasCapability.isSupported(state.device);
      try {
        await _tearDownCaptureSession(
          state.device!,
          unloadModels: !willAutoRejoin,
          preserveDisplay: willAutoRejoin,
          preserveMicListening: softRejoin,
        );
      } catch (_) {
        // Never leave "rejoin intended" set: every later send would be held
        // for a rejoin that is not coming.
        _softRejoinIntended = false;
        rethrow;
      }
    }

    // Kill SignalClient immediately — do not leave a half-alive Room pinging
    // "Could not send message, socket not connected" until the rejoin timer.
    // Realtime websocket recovery is independent of LiveKit.
    try {
      await _tearDownRoomResources(
        preserveVoiceSession: willAutoRejoin || willGlasslessRejoin,
      );
    } catch (e) {
      _log.fine('[ROOM] Teardown after disconnect (non-fatal): $e');
    }
    _dropToIdleAfterRoomTeardown();

    // One drop lands here twice: the connectionState backup first (no reason),
    // then the SDK event. The real reason can arrive during the awaits above,
    // so decide again on what is known now.
    final decision = _rejoinPolicy.decide(DateTime.now());
    _log.info(
      '[ROOM] Rejoin policy reason=${_rejoinPolicy.dropReason?.name} '
      'action=${decision.action.name} delayMs=${decision.delay.inMilliseconds}',
    );
    if (!ref.mounted) {
      _softRejoinIntended = false;
      return;
    }
    if (!decision.allowsRejoin) {
      if (willAutoRejoin || willGlasslessRejoin) {
        await _abandonAutoRejoin(decision);
      } else if (decision.action == LiveKitRejoinAction.giveUp) {
        _markRejoinGivenUp();
      } else if (decision.action == LiveKitRejoinAction.agentEnded) {
        _markAgentEndedSession();
      }
      return;
    }
    var rejoinDelay = decision.delay;
    if (decision.action == LiveKitRejoinAction.rejoinWithFreshToken) {
      if (droppedDuringConnect && _rejoinPolicy.takeConnectTokenReuse()) {
        rejoinDelay = LiveKitRejoinPolicy.defaultDelay;
        _log.info('[ROOM] Old room closed during connect — reusing the token');
      } else {
        // Room and agent dispatch are gone server-side — never reuse the token.
        state = state.copyWith(connectionDetails: null);
      }
    }

    // Auto-reconnect if BLE is still connected and this was an unexpected
    // drop (not user-initiated, not already leaving).
    // Keep the voice audio session held (above) so iOS/Android do not suspend
    // us between teardown and rejoin; rejoin ASAP (short debounce only).
    if (willAutoRejoin) {
      if (midConnectVasLoad) {
        // Do not start a second join while the first is still awaiting VAS
        // load — that races _joinPhase. Finish downloads/compile, then rejoin.
        _pendingSoftRejoinAfterVasLoad = true;
        _ensureAiModelLoadingUiDuringConnectRejoin();
        _log.info(
          '[ROOM] Unexpected drop during connect model load — '
          'defer soft rejoin until models ready (keep downloads)',
        );
      } else {
        final device = state.device!;
        _log.info(
          '[ROOM] Unexpected drop with BLE still connected — rejoining now',
        );
        _scheduleSoftRejoinAfterConnectLoad(
          reason: 'unexpected_drop',
          device: device,
          delay: rejoinDelay,
        );
      }
    } else if (willGlasslessRejoin) {
      if (midConnectVasLoad) {
        _pendingSoftRejoinAfterVasLoad = true;
        _log.info(
          '[ROOM] Phone mode drop during connect model load — '
          'defer soft rejoin until models ready',
        );
      } else {
        _log.info(
          '[ROOM] Unexpected drop in Phone mode — soft rejoining glassless',
        );
        _scheduleGlasslessSoftRejoin(
          reason: 'unexpected_drop_phone',
          delay: rejoinDelay,
        );
      }
    }
    _softRejoinIntended = false;
  }

  /// This pass soft-stopped for a rejoin before the real disconnect reason
  /// arrived, and the policy now says no — finish as a hard stop.
  Future<void> _abandonAutoRejoin(LiveKitRejoinDecision decision) async {
    _softRejoinIntended = false;
    _dropRejoinTimer?.cancel();
    _dropRejoinTimer = null;
    _pendingSoftRejoinAfterVasLoad = false;
    if (_voiceHoldPreservedForSoftRejoin) {
      _voiceHoldPreservedForSoftRejoin = false;
      unawaited(
        LiveKitNativeAudioSession.releaseVoiceSession(
          reason: 'rejoin_policy_${decision.action.name}',
        ),
      );
    }
    if (!ref.mounted) {
      return;
    }
    final device = state.device;
    if (device != null) {
      try {
        await _tearDownCaptureSession(device, unloadModels: true);
      } catch (e) {
        _log.fine('[ROOM] Hard stop after rejoin abandon (non-fatal): $e');
      }
    }
    if (decision.action == LiveKitRejoinAction.giveUp) {
      _markRejoinGivenUp();
    } else if (decision.action == LiveKitRejoinAction.agentEnded) {
      _markAgentEndedSession();
    }
  }

  /// Kicked with duplicateIdentity too many times — stop until the user
  /// reconnects. The connection row already offers retry on `failed`.
  void _markRejoinGivenUp() {
    if (!ref.mounted) {
      return;
    }
    _log.warning(
      '[ROOM] Auto-rejoin stopped — duplicateIdentity kicks exceeded '
      '${LiveKitRejoinPolicy.duplicateIdentityDelays.length} retries',
    );
    _showRoomStopped('Noa is active in another session. Tap to reconnect.');
  }

  /// Stopped by the agent: stay down until the user starts again or changes
  /// the key. The Start / retry control shows on `failed`.
  void _markAgentEndedSession() {
    if (!ref.mounted) {
      return;
    }
    final message = _rejoinPolicy.agentEndedMessage;
    _log.warning('[ROOM] Auto-rejoin stopped — agent said not to reconnect');
    _showRoomStopped(message ?? 'Noa stopped. Tap to reconnect.');
  }

  void _showRoomStopped(String lastError) {
    state = state.copyWith(
      roomStatus: RoomConnectionStatus.failed,
      lastError: lastError,
    );
    // A drop during connect-time model load keeps the loading modal up for
    // the rejoin — there is none now, so do not leave it spinning.
    if (ref.read(bluetoothStatusProvider).displayState ==
        ModalDisplayState.aiModelLoading) {
      ref
          .read(bluetoothStatusProvider.notifier)
          .setState(
            ref.read(glasslessModeNotifierProvider)
                ? ModalDisplayState.idle
                : ModalDisplayState.connected,
          );
    }
  }

  /// Keeps the connect progress panel up across a mid-load LiveKit drop.
  void _ensureAiModelLoadingUiDuringConnectRejoin() {
    if (!ref.mounted) {
      return;
    }
    if (ref.read(glasslessModeNotifierProvider)) {
      return;
    }
    final bt = ref.read(bluetoothStatusProvider.notifier);
    final status = ref.read(bluetoothStatusProvider);
    if (status.displayState == ModalDisplayState.aiModelLoading) {
      return;
    }
    final mode = state.voiceSessionMode;
    final registry = ref.read(modelRegistryProvider);
    final includeVision = SessionConnectModelGate.shouldIncludeVisionOnConnect(
      glasslessPhone: false,
      mode: mode,
    );
    if (!SessionConnectModelGate.shouldShowConnectModelUi(
      mode,
      registry,
      includeVision: includeVision,
    )) {
      return;
    }
    bt
      ..setState(ModalDisplayState.aiModelLoading)
      ..setProgress(
        SessionConnectModelGate.connectUiProgress(
          registry,
          mode,
          includeVision: includeVision,
        ),
        SessionConnectModelGate.connectUiPhaseLabel(
          registry,
          mode,
          includeVision: includeVision,
        ),
      );
  }

  /// Delay for a soft rejoin. Callers that did not decide themselves (rejoin
  /// deferred until connect-time model load ends) still get the policy backoff.
  /// Null = the policy no longer allows an auto-rejoin for this drop.
  Duration? _resolveRejoinDelay(Duration? delay, String reason) {
    if (delay != null) {
      return delay;
    }
    final decision = _rejoinPolicy.decide(DateTime.now());
    if (!decision.allowsRejoin) {
      _log.info(
        '[ROOM] Soft rejoin skipped ($reason) — policy ${decision.action.name}',
      );
      unawaited(_abandonAutoRejoin(decision));
      return null;
    }
    return decision.delay;
  }

  /// Soft LiveKit rejoin after an unexpected drop (optionally deferred until
  /// connect-time model load finishes).
  void _scheduleSoftRejoinAfterConnectLoad({
    required String reason,
    BrilliantDevice? device,
    Duration? delay,
  }) {
    final target = device ?? state.device;
    if (target == null ||
        state.manuallyDisconnected ||
        !ref.mounted ||
        _liveKitPausedForCharging) {
      _pendingSoftRejoinAfterVasLoad = false;
      if (_liveKitPausedForCharging) {
        _log.info('[ROOM] Soft rejoin skipped ($reason) — charging pause');
      }
      return;
    }
    _pendingSoftRejoinAfterVasLoad = false;
    _dropRejoinTimer?.cancel();
    final rejoinDelay = _resolveRejoinDelay(delay, reason);
    if (rejoinDelay == null) {
      return;
    }
    _log.info(
      '[ROOM] Soft rejoin scheduled ($reason, ${rejoinDelay.inMilliseconds}ms)',
    );
    _dropRejoinTimer = Timer(rejoinDelay, () {
      if (_rejoinPolicy.agentEndedMessage != null) {
        // The agent's reconnect=false error landed after this drop was
        // scheduled (event and room delete arrived out of order).
        _log.info('[ROOM] Soft rejoin cancelled — agent said not to reconnect');
        unawaited(
          _abandonAutoRejoin(
            const LiveKitRejoinDecision(
              LiveKitRejoinAction.agentEnded,
              Duration.zero,
            ),
          ),
        );
        return;
      }
      if (!ref.mounted ||
          state.device == null ||
          state.manuallyDisconnected ||
          _liveKitPausedForCharging) {
        if (_voiceHoldPreservedForSoftRejoin) {
          _voiceHoldPreservedForSoftRejoin = false;
          unawaited(
            LiveKitNativeAudioSession.releaseVoiceSession(
              reason: 'soft_rejoin_aborted',
            ),
          );
        }
        return;
      }
      if (_joinPhase == _JoinPhase.joining ||
          _joinPhase == _JoinPhase.leaving) {
        // Still inside the original join await — retry shortly.
        _pendingSoftRejoinAfterVasLoad = true;
        _log.info(
          '[ROOM] Soft rejoin deferred — join phase still ${_joinPhase.name}',
        );
        _dropRejoinTimer = Timer(const Duration(milliseconds: 400), () {
          _scheduleSoftRejoinAfterConnectLoad(
            reason: '${reason}_retry',
            delay: LiveKitRejoinPolicy.defaultDelay,
          );
        });
        return;
      }
      _log.info('[ROOM] Auto-reconnecting LiveKit after unexpected drop');
      unawaited(_enterIdleState(state.device!, preserveVasModels: true));
    });
  }

  /// Phone/glassless soft LiveKit rejoin (no Halo [state.device] required).
  void _scheduleGlasslessSoftRejoin({required String reason, Duration? delay}) {
    if (state.manuallyDisconnected || !ref.mounted) {
      _pendingSoftRejoinAfterVasLoad = false;
      return;
    }
    _pendingSoftRejoinAfterVasLoad = false;
    _dropRejoinTimer?.cancel();
    final rejoinDelay = _resolveRejoinDelay(delay, reason);
    if (rejoinDelay == null) {
      return;
    }
    _log.info(
      '[ROOM] Soft glassless rejoin scheduled '
      '($reason, ${rejoinDelay.inMilliseconds}ms)',
    );
    _dropRejoinTimer = Timer(rejoinDelay, () {
      if (_rejoinPolicy.agentEndedMessage != null) {
        // The agent's reconnect=false error landed after this drop was
        // scheduled (event and room delete arrived out of order).
        _log.info('[ROOM] Soft rejoin cancelled — agent said not to reconnect');
        unawaited(
          _abandonAutoRejoin(
            const LiveKitRejoinDecision(
              LiveKitRejoinAction.agentEnded,
              Duration.zero,
            ),
          ),
        );
        return;
      }
      if (!ref.mounted ||
          state.manuallyDisconnected ||
          !ref.read(glasslessModeNotifierProvider)) {
        if (_voiceHoldPreservedForSoftRejoin) {
          _voiceHoldPreservedForSoftRejoin = false;
          unawaited(
            LiveKitNativeAudioSession.releaseVoiceSession(
              reason: 'soft_rejoin_aborted_phone',
            ),
          );
        }
        return;
      }
      if (_joinPhase == _JoinPhase.joining ||
          _joinPhase == _JoinPhase.leaving) {
        _pendingSoftRejoinAfterVasLoad = true;
        _log.info(
          '[ROOM] Glassless soft rejoin deferred — join phase still '
          '${_joinPhase.name}',
        );
        _dropRejoinTimer = Timer(const Duration(milliseconds: 400), () {
          _scheduleGlasslessSoftRejoin(
            reason: '${reason}_retry',
            delay: LiveKitRejoinPolicy.defaultDelay,
          );
        });
        return;
      }
      if (_room?.connectionState == ConnectionState.connected &&
          state.roomStatus == RoomConnectionStatus.connected) {
        return;
      }
      _log.info(
        '[ROOM] Auto-reconnecting LiveKit (phone/glassless) after drop',
      );
      unawaited(initializeGlassless());
    });
  }

  /// Room teardown stops VAS/audio but does not always clear [SessionPhase].
  /// Without this, UI can show NOA "Off" while [startVoiceSession] still skips.
  void _dropToIdleAfterRoomTeardown() {
    if (state.sessionPhase == SessionPhase.capturing ||
        state.sessionPhase == SessionPhase.conversing) {
      state = state.copyWith(sessionPhase: SessionPhase.idle);
    }
  }

  /// Register any agent already in the room (late join during VAS load).
  Future<void> _syncAgentParticipantFromRoom() async {
    final room = _room;
    if (room == null || !ref.mounted) {
      return;
    }
    for (final p in room.remoteParticipants.values) {
      await _handleParticipantConnected(p);
    }
    if (state.agent == null) {
      _log.warning(
        '[AGENT] No agent participant after VAS load — '
        'set_attention(conversing) will fail until agent joins',
      );
    } else {
      _log.info('[AGENT] Synced after VAS load: ${state.agent!.identity}');
    }
  }

  Future<void> _cancelAgentEventsSubscription() async {
    final cancel = _agentEventsCancel;
    _agentEventsCancel = null;
    if (cancel == null) {
      return;
    }
    try {
      await cancel();
    } catch (e) {
      _log.fine('[AGENT] events cancel (non-fatal): $e');
    }
  }

  Future<void> _handleParticipantConnected(
    RemoteParticipant participant,
  ) async {
    final isAgent =
        participant.kind == ParticipantKind.AGENT &&
        participant.identity.startsWith('agent-');

    // VAS early-completes [_connectionCompleter] before models/enrollment finish.
    // Agents that arrive in that window must still be registered — otherwise
    // set_attention(conversing) hits agent==null ("assistant isn't available").
    // Completer only gates cloud "wait for agent audio" join; never agent bookkeeping.
    if (!isAgent) {
      if (_connectionCompleter?.isCompleted == true) {
        return;
      }
      return;
    }

    // Idempotent on the participant *object*, not the identity string. A
    // rejoin into the same room (agent job still alive) hands us a new
    // RemoteParticipant for the same identity; the old events subscription
    // belongs to the disposed Room and fires nothing. Matching on identity
    // skipped the subscription, so quota and lk.agent.state updates never
    // reached the app after a reconnect.
    final registered = state.agent;
    if (registered != null && identical(registered.participant, participant)) {
      _log.fine('[AGENT] Already registered: ${participant.identity}');
      return;
    }
    if (registered?.identity == participant.identity) {
      _log.info(
        '[AGENT] Re-registering ${participant.identity} — new participant '
        'object (room rejoin)',
      );
    }
    await _cancelAgentEventsSubscription();

    _log.info('[AGENT] Connected: ${participant.identity}');
    _log.fine('[AGENT] Attributes: ${participant.attributes}');

    // A new agent process starts with default attention. Any ack we hold
    // belongs to the previous worker — drop it, and resync if we were mid-turn.
    final replacedAgent = state.agent != null;
    _dropAgentAttentionAck(
      reason: replacedAgent ? 'agent_replaced' : 'agent_connected',
    );

    final initialQuota = participant.attributes['quota'];
    if (initialQuota != null && ref.mounted) {
      ref
          .read(quotaNotifierProvider.notifier)
          .updateFromAttribute(initialQuota);
      _applyQuotaGate();
    }

    state = state.copyWith(
      agent: AgentParticipant(
        identity: participant.identity,
        participant: participant,
      ),
    );

    if (replacedAgent) {
      // Mid-session worker swap: re-assert our capturing/conversing intent on
      // the new agent now that it is registered as the RPC target.
      _invalidateAndResyncAgentAttention(reason: 'agent_replaced');
    }

    final initialAgentState = participant.attributes['lk.agent.state'];
    if (initialAgentState != null && ref.mounted) {
      noteCloudAgentLifecycleState(initialAgentState);
      _notifyVasTranscriptionAgentState(initialAgentState);
      ref
          .read(conversationCoordinatorProvider.notifier)
          .notifyAgentLifecycleState(initialAgentState);
      _log.info('[AGENT_STATE] initial → $initialAgentState');
    }

    _agentEventsCancel = participant.events.listen((event) {
      _log.fine('[AGENT_EVENTS] ${event.runtimeType}');

      if (event is TrackSubscribedEvent &&
          event.publication.kind == TrackType.AUDIO) {
        _onAgentAudioTrackSubscribed();
      }

      if (event is ParticipantAttributesChanged) {
        _log.info('[AGENT_STATE] Attributes changed: ${event.attributes}');

        final quotaRaw = event.attributes['quota'];
        if (quotaRaw != null && ref.mounted) {
          ref
              .read(quotaNotifierProvider.notifier)
              .updateFromAttribute(quotaRaw);
          if (ref.read(quotaNotifierProvider).shouldBlockClientInputs) {
            unawaited(_onQuotaExceeded());
          }
        }

        final agentState = event.attributes['lk.agent.state'];
        if (agentState != null) {
          noteCloudAgentLifecycleState(agentState);
          _notifyVasTranscriptionAgentState(agentState);
          ref
              .read(conversationCoordinatorProvider.notifier)
              .notifyAgentLifecycleState(agentState);
          final isSpeaking = agentState == 'speaking';
          _log.info('[AGENT_STATE] → $agentState (isSpeaking: $isSpeaking)');

          if (agentState == 'thinking') {
            _notePendingChatAgentAck();
            ref.read(voiceTurnLatencyTrackerProvider.notifier).recordAgentAck();
            _flushPendingCloudUserBubble(reason: 'agent thinking');
            // Seal now so late interim STT cannot open a second blue bubble.
            _closeCloudUserTranscriptBubble(reason: 'agent thinking');
            _onAgentThinkingForTranscription();
            if (ref.mounted) {
              final isSpeaking = ref.read(agentSpeakingProvider);
              if (!ref.read(isNoteTakingActiveProvider) &&
                  state.sessionPhase == SessionPhase.conversing &&
                  !isSpeaking) {
                unawaited(
                  ref
                      .read(displayControllerProvider.notifier)
                      .showConversingThinking(),
                );
              }
              // Only after commit → awaitingAgent. Never during an open user
              // turn (pause mid-sentence / thinking attr race).
              final phase = ref.read(conversationCoordinatorProvider);
              if (phase == ConversationPhase.awaitingAgent) {
                ref
                    .read(agentToolActivityProvider.notifier)
                    .reportAwaitingReply();
              }
              ref.read(chatOverlayNotifierProvider.notifier).setTyping(false);
            }
            // Full on-device only — hybrid must play cloud WebRTC audio.
            if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice &&
                _liveKitIsVasVoiceTurn(
                  ref,
                  _lastInputWasVoice,
                  mode: state.voiceSessionMode,
                  sessionPhase: state.sessionPhase,
                  textQueuedAt: _textQueuedAt,
                )) {
              ref
                  .read(ttsAudioServiceProvider.notifier)
                  .prepareForAgentResponse();
              ref
                  .read(agentSpeakingProvider.notifier)
                  .beginDeferCloudSpeaking();
            }
          } else if (agentState == 'listening') {
            if (ref.mounted && !ref.read(isNoteTakingActiveProvider)) {
              if (state.sessionPhase == SessionPhase.conversing) {
                // In fullOnDevice mode, the cloud agent says "listening" as soon as
                // it finishes streaming text tokens, but local TTS is either
                // preparing or playing audio for seconds to come. The local TTS
                // completion path (stopSpeechWave / postResponse) owns returning
                // the display to "Listening".
                final isFullOnDevice =
                    state.voiceSessionMode == VoiceSessionMode.fullOnDevice;
                final ttsLocked =
                    isFullOnDevice ||
                    ref.read(agentSpeakingProvider.notifier).isLocalTtsLocked ||
                    ref.read(ttsAudioServiceProvider);
                if (!ttsLocked) {
                  unawaited(
                    ref
                        .read(displayControllerProvider.notifier)
                        .showConversingListening(),
                  );
                }
              }
            }
            unawaited(_settleAgentReplyOnAgentListening());
            ref.read(agentSpeakingProvider.notifier).endDeferCloudSpeaking();
            // thinking→listening with no TTS left sticky prep that blocked
            // the next user EOT on full on-device.
            try {
              ref
                  .read(ttsAudioServiceProvider.notifier)
                  .clearPreparedAgentResponse(reason: 'agent_listening');
            } catch (_) {}
            _unsealCloudUserTranscriptBubble();
            if (ref.mounted) {
              // Turn finished (or empty) — drop thinking / tool latency row.
              ref.read(agentToolActivityProvider.notifier).clear();
              final glasslessVoiceTurn =
                  VasCapability.isSupported() &&
                  _liveKitIsVasVoiceTurn(
                    ref,
                    _lastInputWasVoice,
                    mode: state.voiceSessionMode,
                    sessionPhase: state.sessionPhase,
                    textQueuedAt: _textQueuedAt,
                  ) &&
                  _isGlasslessLiveKitSession(ref, sessionDevice: state.device);
              if (glasslessVoiceTurn &&
                  ref.read(conversationCoordinatorProvider) ==
                      ConversationPhase.idle &&
                  !ref.read(agentSpeakingProvider) &&
                  !ref
                      .read(ttsAudioServiceProvider.notifier)
                      .isExpectingAgentSpeech) {
                ref
                    .read(conversationCoordinatorProvider.notifier)
                    .armPostResponseForVoiceFollowUp();
              }
              final vasVoiceTurn =
                  VasCapability.isSupported() &&
                  _liveKitIsVasVoiceTurn(
                    ref,
                    _lastInputWasVoice,
                    mode: state.voiceSessionMode,
                    sessionPhase: state.sessionPhase,
                    textQueuedAt: _textQueuedAt,
                  );
              // Cloud agent returns to listening while local TTS may still
              // be streaming — keep the in-thread placeholder / reply bubble.
              if (!vasVoiceTurn) {
                ref
                    .read(chatOverlayNotifierProvider.notifier)
                    .cancelAgentReplyPlaceholder();
              }
            }
          }

          final haloBleRoute = LiveKitConfig.isHaloBleAudioRoute(
            ref.read(audioOutputProvider),
          );
          if (!isSpeaking) {
            clearAgentPcmBargeInSuppression('agent $agentState');
          } else {
            _flushPendingCloudUserBubble(reason: 'agent speaking');
            _closeCloudUserTranscriptBubble(reason: 'agent speaking');
            // Agent audio started — drop tool_activity latency mask now.
            if (ref.mounted) {
              ref.read(agentToolActivityProvider.notifier).clear();
              ref.read(chatOverlayNotifierProvider.notifier).setTyping(false);
            }
          }
          if (isSpeaking && haloBleRoute) {
            // Attach Halo tap then mute phone (never mute first on Android).
            unawaited(_ensureHaloCloudDownlink());
          }
          ref
              .read(agentSpeakingProvider.notifier)
              .setState(
                isSpeaking,
                tailOnEnd: !isSpeaking,
                tail: LiveKitConfig.rtcPcmSpeakingTail,
              );

          // On non-VAS (Android): voice queries never call sendChatText,
          // so _textQueuedAt stays null/old for voice-triggered turns.
          // We use a 5-second window: if a text was sent within the last 5 s
          // when 'thinking' fires, it's a text turn → keep text mode.
          // Otherwise it must be a voice turn → restore audio mode.
          //
          // This is explicitly timestamp-based rather than a boolean flag to
          // avoid the race condition where 'thinking' fires before
          // sendChatText even runs (leaving a stale boolean permanently set).
          if (agentState == 'thinking' && !VasCapability.isSupported()) {
            final now = DateTime.now();
            final msSinceText = _textQueuedAt == null
                ? 999999
                : now.difference(_textQueuedAt!).inMilliseconds;
            if (msSinceText < _textTurnWindowMs) {
              // A text was recently sent — this thinking is for a text turn.
              // Consume the timestamp so the NEXT thinking isn't fooled.
              _log.info(
                '[AGENT_STATE] Text turn detected (${msSinceText}ms since send) — keeping text mode',
              );
              _textQueuedAt = null;
            } else if (!_lastInputWasVoice) {
              // No recent text — voice triggered this turn but mode is still
              // text from a previous text send — restore audio mode.
              _lastInputWasVoice = true;
              final glasslessVasVoice =
                  state.voiceSessionMode == VoiceSessionMode.fullOnDevice &&
                  _isGlasslessLiveKitSession(ref, sessionDevice: state.device);
              if (glasslessVasVoice) {
                _log.info(
                  '[AGENT_STATE] Glassless voice turn — keeping text output mode',
                );
                ref
                    .read(agentRpcClientProvider.notifier)
                    .setOutputMode(AgentOutputMode.text)
                    .catchError((Object e) {
                      _log.warning(
                        '[AGENT_STATE] Failed to set text output mode: $e',
                      );
                      return '';
                    })
                    .ignore();
              } else {
                final route = ref.read(audioOutputProvider);
                final restoreMode = LiveKitConfig.isHaloBleAudioRoute(route)
                    ? LiveKitConfig.agentAudioOutputMode
                    : AgentOutputMode.audioWebRtc;
                _log.info(
                  '[AGENT_STATE] Voice turn detected (text sent ${msSinceText}ms ago) — restoring ${restoreMode.value}',
                );
                ref
                    .read(agentRpcClientProvider.notifier)
                    .setOutputMode(restoreMode)
                    .catchError((Object e) {
                      _log.warning(
                        '[AGENT_STATE] Failed to restore output mode: $e',
                      );
                      return '';
                    })
                    .ignore();
              }
            }
          }
        }
      }

      if (event is TrackPublishedEvent &&
          _connectionCompleter?.isCompleted == false) {
        _handleTrackPublished(event.publication);
      }
    });

    for (final pub in participant.trackPublications.values) {
      _handleTrackPublished(pub);
    }
  }

  void _handleTrackPublished(RemoteTrackPublication<RemoteTrack> publication) {
    final joinPending =
        _connectionCompleter != null && !_connectionCompleter!.isCompleted;

    // Subscribe hybrid/cloud agent audio even after join completes.
    if (!joinPending) {
      if (publication.kind == TrackType.AUDIO &&
          state.voiceSessionMode != VoiceSessionMode.fullOnDevice) {
        _subscribeCloudAgentAudio(publication, completeJoin: false);
      }
      return;
    }

    if (publication.kind == TrackType.DATA) {
      _log.info('[TRACK] Data track — subscribing');
      if (!publication.subscribed) {
        publication.subscribe().catchError((e) {
          _log.warning('[TRACK] Data subscribe failed: $e');
        });
      }
    }

    if (publication.kind == TrackType.AUDIO) {
      // Full on-device: local TTS only. Hybrid needs the cloud track.
      if (state.voiceSessionMode == VoiceSessionMode.fullOnDevice) {
        _log.info(
          '[TRACK] Full on-device VAS — skipping agent WebRTC audio subscribe',
        );
        if (!_connectionCompleter!.isCompleted) {
          _connectionCompleter!.complete();
        }
        return;
      }

      _subscribeCloudAgentAudio(publication, completeJoin: true);
    }
  }

  void _subscribeCloudAgentAudio(
    RemoteTrackPublication<RemoteTrack> publication, {
    required bool completeJoin,
  }) {
    _log.info('[TRACK] Audio track (subscribed: ${publication.subscribed})');

    Future<void> ensureSubscribed() async {
      if (!publication.subscribed) {
        _log.info('[TRACK] Subscribing to audio track');
        await publication.subscribe();
      }
    }

    ensureSubscribed()
        .then((_) async {
          _log.info('[TRACK] Audio track subscribed');

          state = state.copyWith(
            agent: state.agent?.copyWith(
              audioPublication: publication,
              isSubscribed: true,
            ),
          );

          if (completeJoin &&
              _connectionCompleter != null &&
              !_connectionCompleter!.isCompleted) {
            _connectionCompleter!.complete();
          }

          // VAS: defer capturing until models finish (avoid ANE session fights).
          // Non-VAS: enter immediately.
          final currentDevice = state.device;
          if (currentDevice != null &&
              !VasCapability.isSupported(currentDevice)) {
            if (_liveKitPausedForCharging) {
              _log.info('[TRACK] Charging pause — skip capturing');
            } else {
              await _startCaptureSession(currentDevice);
            }

            if (state.device == null) {
              return;
            }

            if (currentDevice.type == BrilliantDeviceType.halo &&
                !_liveKitPausedForCharging) {
              final audioRoute = ref.read(audioOutputProvider);
              if (LiveKitConfig.isHaloBleAudioRoute(audioRoute)) {
                _log.info(
                  '[AUDIO_ROUTING] Enabling Halo PCM for route: $audioRoute',
                );
                await _attachAgentAudioDownlink();
              }
            }
          } else if (!completeJoin) {
            // Late hybrid subscribe after join — attach Halo/phone tap now.
            _onAgentAudioTrackSubscribed();
          }
        })
        .catchError((error) {
          _log.warning('[TRACK] Audio subscribe error: $error');
          if (completeJoin &&
              _connectionCompleter != null &&
              !_connectionCompleter!.isCompleted) {
            _connectionCompleter!.completeError(error);
          } else if (completeJoin) {
            _log.warning(
              '[TRACK] Post-connect setup failed — forcing disconnect',
            );
            final device = state.device;
            if (device != null) {
              _enterLeavingState(device).catchError(
                (e) =>
                    _log.warning('[TRACK] Error during forced disconnect: $e'),
              );
            } else {
              _leaveRoom().catchError(
                (e) => _log.warning('[TRACK] Error leaving room: $e'),
              );
            }
          }
        });
  }

  void _applyQuotaGate() {
    if (!ref.mounted) {
      return;
    }
    final quota = ref.read(quotaNotifierProvider);
    if (!isClientQuotaBlocked(quota: quota)) {
      SubscriptionLimitPrompt.notifyAccessUnblocked();
      return;
    }
    unawaited(_onQuotaExceeded());
  }

  /// Client-side hard stop when daily quota is exceeded (agent still in room).
  Future<void> _onQuotaExceeded() async {
    if (!ref.mounted) {
      return;
    }
    final quota = ref.read(quotaNotifierProvider);
    if (!isClientQuotaBlocked(quota: quota)) {
      SubscriptionLimitPrompt.notifyAccessUnblocked();
      return;
    }
    _log.warning('[QUOTA] Limit reached — blocking client inputs');
    try {
      await ref
          .read(agentRpcClientProvider.notifier)
          .deliverUserFacingMessage(
            quotaExceededSpokenMessage(),
            dedupeKey: 'quota_exceeded',
          );
    } catch (e) {
      _log.warning('[QUOTA] deliverUserFacingMessage failed: $e');
    }
    try {
      await SubscriptionLimitPrompt.showIfNeeded(ref.read);
    } catch (e) {
      _log.warning('[QUOTA] subscription dialog failed: $e');
    }
    // VAS: freeze wake-word → conversing and return to capturing. Non-VAS Halo
    // keeps conversing + live mic — enterCapturingPhase would call
    // set_attention(capturing) and strand the session in a non-listening state.
    if (VasCapability.isSupported(state.device)) {
      try {
        ref.read(voiceActivityServiceProvider.notifier).suspendInference();
      } catch (e) {
        _log.fine('[QUOTA] VAS suspend failed: $e');
      }
      try {
        await enterCapturingPhase(updateDisplay: false);
      } catch (e) {
        _log.warning('[QUOTA] enterCapturingPhase failed: $e');
      }
    } else {
      _log.info(
        '[QUOTA] Non-VAS session — keeping conversing (mic stays live)',
      );
    }
  }

  // Abstract cross-mixin method stubs — implemented in other mixins
  Future<void> _tearDownCaptureSession(
    BrilliantDevice device, {
    bool? unloadModels,
    bool preserveDisplay = false,
    bool preserveMicListening = false,
  });
  Future<void> _startCaptureSession(BrilliantDevice device);
  Future<void> _ensurePostRejoinMicAndHint(
    BrilliantDevice device, {
    required String reason,
  });
  void _scheduleVasListeningAgentConfig({
    Duration initialDelay = const Duration(milliseconds: 500),
  });
  Future<void> _attachAgentAudioDownlink();
  Future<void> _ensureHaloCloudDownlink();
  void clearAgentPcmBargeInSuppression(String reason);
  void noteCloudAgentLifecycleState(String agentState);
  void _flushPendingCloudUserBubble({required String reason});

  /// `nlp_batch: "true"` was sent in this room (so a later "false" matters).
  bool _glinerelBatchSent = false;

  /// Dev Tools GLiNEREL: this session sends `user_nlp` batches (full
  /// on-device speech and a mode on).
  bool get _glinerelBatching =>
      state.voiceSessionMode == VoiceSessionMode.fullOnDevice &&
      GlinerelConversationWire.batching;
  void _closeCloudUserTranscriptBubble({required String reason});
  void _unsealCloudUserTranscriptBubble();
  void _onAgentAudioTrackSubscribed();
  Future<void> _setupTranscriptionHandler();
  void _registerAgentChatStreamHandler();
  void _onAgentThinkingForTranscription();
  void _notifyVasTranscriptionAgentState(String agentState);
  Future<void> _disposeTranscriptionAdapter();
  Future<void> _settleAgentReplyOnAgentListening();
  Future<void> enterCapturingPhase({bool updateDisplay = true});
}
