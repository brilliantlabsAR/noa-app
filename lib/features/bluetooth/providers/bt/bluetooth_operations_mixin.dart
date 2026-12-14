part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

mixin BluetoothOperationsMixin on _$BluetoothController {
  // ── Cross-mixin methods (implemented by the sibling Bluetooth mixins) ──
  // _BluetoothScanMixin
  Future<void> startScanning();
  Future<void> stopScanning();
  // _BluetoothConnectMixin
  Future<bool> connect(BrilliantScannedDevice device, {bool silent = false});
  Future<void> disconnect({
    bool userInitiated = false,
    bool clearPairing = false,
  });
  // _BluetoothReconnectMixin
  void _clearStaleBleLinkForHaloPostUpdateReconnect();
  Future<void> _handleHaloFirmwareUpdateSucceeded(String deviceId);
  bool _isBleLinkDown();
  bool _isBleLinkDownDuringHaloPostUpdate();
  bool _isHaloPostUpdateDfuActive();
  void _syncDeviceControllerBleLink(bool connected);
  void _syncHaloDfuWaitUi();
  void cancelHaloPostUpdateReconnect();
  Future<void> reconnectImmediately();
  Future<void> reconnectToLastDevice({
    bool haloPostUpdate = false,
    bool forceCancelInFlight = false,
  });
  // _BluetoothDeviceMixin
  String _getUserFriendlyErrorMessage(dynamic error);
  Future<void> cancelConnection({bool runAndroidGattCleanup = false});
  Future<bool> checkForSystemConnectedDevices({bool autoConnect = true});
  Future<void> handleConnectionTimeout();
  void recordDeviceActivity();
  // _BluetoothLinkSetupMixin
  Future<bool> _checkForSystemConnectedDevice(String deviceId);
  Future<void> _completePendingLiveKitInitIfNeeded();
  bool _isLinkedToPairedDevice({String? deviceId});
  Future<void> _performPostConnectionSetup(BrilliantDevice device);
  Future<BrilliantScannedDevice?> _quickScanForDevice(String deviceId);
  Future<void> _recoverLiveKitAfterBleReconnect(BrilliantDevice device);
  Future<BrilliantScannedDevice?> _tieredScanForDevice(String deviceId);
  // _BluetoothConnectionStateMixin
  void _cleanupResources();
  void _handleConnectionStateChange(
    BrilliantConnectionState connectionState,
    BrilliantDevice device,
  );
  void _safeUpdateState(
    BluetoothControllerState Function(BluetoothControllerState) updater,
  );
  void _startConnectionTimeoutCountdown();
  void _startIosReconnectPoll();
  void _stopIosReconnectPoll();

  // Services
  late final BluetoothScanner _scanner;
  late final BluetoothReconnector _reconnector;
  late final BluetoothPreferences _prefs;
  late final AndroidBtManager _androidBtManager;
  late final IosBtManager _iosBtManager;

  // Stream subscriptions
  StreamSubscription<BrilliantScannedDevice>? _scanSubscription;
  StreamSubscription<BrilliantDevice>? _connectionSubscription;
  StreamSubscription? _dfuStateSubscription;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  bool _runtimeStarted = false;
  bool _deferRuntimeUntilForeground = false;
  Timer? _connectionTimeoutTimer;
  Timer? _countdownUpdateTimer;
  Timer? _iosReconnectPollTimer;
  final List<Timer> _haloPostUpdateReconnectTimers = [];
  Timer? _haloPostUpdateReconnectRetryTimer;

  /// Bounded setup retries after a PATH A REPL firmware-check failure while
  /// the BLE link stays up (e.g. Halo in the charging hold).
  static const List<Duration> _replSetupRetryDelays = [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
  ];
  int _replSetupRetryCount = 0;
  Timer? _replSetupRetryTimer;

  // Guards
  bool _isIosReconnectPollInFlight = false;

  /// Android: keep connectedDevice FGS alive while Halo/Frame BLE session is up
  /// so OEM battery killers are less likely to suspend WW/LiveKit soft-rejoin.
  void _ensureAndroidBleForegroundService({String? deviceName}) {
    if (!Platform.isAndroid) {
      return;
    }
    unawaited(() async {
      try {
        await startForegroundService(deviceName: deviceName);
        updateConnectionStatus(
          ConnectionStatus.connected,
          deviceName: deviceName,
        );
      } catch (e) {
        _log.fine('[BT] FGS ensure non-fatal: $e');
      }
    }());
  }

  void _markAndroidBleForegroundServiceDisconnected() {
    if (!Platform.isAndroid) {
      return;
    }
    unawaited(() async {
      try {
        updateConnectionStatus(ConnectionStatus.disconnected);
        await stopForegroundService();
      } catch (e) {
        _log.fine('[BT] FGS disconnect stop non-fatal: $e');
      }
    }());
  }

  /// True while awaiting system-paired lookup before attaching the main BLE stream.
  bool _scanBootstrapInProgress = false;

  // Connection state flags
  bool _isPerformingPostConnectionSetup = false;
  int _bleSetupEpoch = 0;

  /// Bumped on Phone abort / user cancel so in-flight GATT connect results are ignored.
  int _bleConnectGeneration = 0;
  bool _lastConnectionWasSilent = false;
  bool _isConnecting = false;
  bool _isReconnecting = false; // Guard against duplicate reconnection attempts

  /// Bumped whenever a reconnect request supersedes older delayed/in-flight work.
  int _reconnectRequestGeneration = 0;
  Timer? _deferredReconnectGateTimer;
  DateTime? _lastDisconnectSoundAt;

  /// Claims the reconnect gate. Older callers with a stale [generation] must bail.
  int _claimReconnectRequest(String source, {bool cancelInFlight = true}) {
    final generation = ++_reconnectRequestGeneration;
    _log.fine('BLE reconnect claimed gen=$generation source=$source');
    _deferredReconnectGateTimer?.cancel();
    _deferredReconnectGateTimer = null;
    if (cancelInFlight) {
      _reconnector.cancel();
      _isReconnecting = false;
    }
    return generation;
  }

  bool _isReconnectRequestCurrent(int generation) =>
      generation == _reconnectRequestGeneration;

  void _playBleDisconnectSound() {
    final now = DateTime.now();
    final last = _lastDisconnectSoundAt;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      return;
    }
    _lastDisconnectSoundAt = now;
    ref.read(bleConnectionSoundServiceProvider).playDisconnected();
  }

  int _bumpBleConnectGeneration() {
    _bleConnectGeneration++;
    return _bleConnectGeneration;
  }

  bool _isBleConnectGenCurrent(int gen) => gen == _bleConnectGeneration;

  // Connected device reference
  BrilliantDevice? _connectedDevice;

  /// BLE setup finished but Lua/scripts were not ready — init LiveKit when
  /// [DeviceController.isLuaRunning] and script upload complete.
  BrilliantDevice? _pendingLiveKitInitDevice;
  bool _liveKitInitInFlight = false;

  Future<BluetoothAdapterState> _resolveAdapterStateNow({
    Duration timeout = const Duration(milliseconds: 600),
  }) async {
    try {
      return await FlutterBluePlus.adapterState.first.timeout(timeout);
    } catch (_) {
      return FlutterBluePlus.adapterStateNow;
    }
  }

  BluetoothControllerState buildBluetoothState() {
    // Initialize services
    _scanner = BluetoothScanner();
    _androidBtManager = AndroidBtManager();
    _iosBtManager = IosBtManager();

    _reconnector = BluetoothReconnector(
      onCheckSystemDevice: (deviceId) =>
          _checkForSystemConnectedDevice(deviceId),
      onScanForDevice: (deviceId) => _tieredScanForDevice(deviceId),
      onConnect: (device) => connect(device, silent: true),
      onReconnectStateChanged: (isReconnecting, attempts) {
        _safeUpdateState(
          (s) => s.copyWith(
            isAutoReconnecting: isReconnecting,
            reconnectAttempts: attempts,
          ),
        );
      },
      onReconnectComplete: (success, errorMessage) {
        if (!success) {
          if (_isLinkedToPairedDevice()) {
            _log.fine(
              'Auto-reconnect failed but paired device is still linked',
            );
            return;
          }
          const friendlyMessage =
              "Couldn't find your Halo. Keep it nearby and powered on.";
          ref
              .read(bluetoothStatusProvider.notifier)
              .setState(ModalDisplayState.offline);
          _safeUpdateState(
            (s) => s.copyWith(
              errorMessage: errorMessage ?? friendlyMessage,
              connectionState: BluetoothConnectionState.offline,
              isAutoReconnecting: false,
            ),
          );
        }
      },
    );

    _prefs = BluetoothPreferences(UserPrefs());

    // Set up cleanup on disposal
    ref.onDispose(() {
      _log.info("Disposing BluetoothController");
      _cleanupResources();
      _scanner.dispose();
      _reconnector.dispose();
    });

    // Set up DFU state subscription
    _setupDfuStateSubscription();

    ref.listen(appStateManagerProvider.select((s) => s.isLoggedIn), (
      previous,
      next,
    ) {
      if (previous == true && !next) {
        unawaited(releaseSessionOnLogout());
        return;
      }
      if (next && previous != next) {
        unawaited(_resumeBleAfterAuthentication());
      }
    });

    // Observer only: the device controller reads this controller, so this
    // must not register a dependency edge back to it.
    final luaScriptSub = ref.container.listen(
      deviceControllerProvider.select((s) => (s.isLuaRunning, s.scriptStatus)),
      (previous, next) {
        final (luaRunning, scriptStatus) = next;
        if (!luaRunning) {
          return;
        }
        if (scriptStatus == ScriptUploadStatus.uploading ||
            scriptStatus == ScriptUploadStatus.checking ||
            scriptStatus == ScriptUploadStatus.error) {
          return;
        }
        unawaited(_completePendingLiveKitInitIfNeeded());
      },
    );
    ref.onDispose(luaScriptSub.close);

    // Defer FlutterBluePlus / native CBCentralManager until after the first
    // frame. Eager adapterState.listen during cold start has correlated with
    // intermittent DartWorker EXC_BAD_ACCESS on iOS debug builds.
    _scheduleDeferredRuntimeStart();

    return const BluetoothControllerState();
  }

  void _scheduleDeferredRuntimeStart() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!ref.mounted) {
        return;
      }
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        if (!ref.mounted) {
          return;
        }
        unawaited(_startRuntimeIfNeeded());
      });
    });
  }

  /// Called from [MainApp] lifecycle — starts BLE only after foreground resume.
  // ── Runtime / lifecycle ───────────────────────────────────────

  void handleAppLifecycleState(AppLifecycleState lifecycleState) {
    if (lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    if (!_deferRuntimeUntilForeground && _runtimeStarted) {
      return;
    }
    unawaited(_startRuntimeIfNeeded());
  }

  bool _isAppForegroundForBle() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle == null) {
      return true;
    }
    return lifecycle == AppLifecycleState.resumed;
  }

  Future<bool> _isIosBluetoothAuthorized() async {
    if (!Platform.isIOS) {
      return true;
    }
    try {
      const channel = MethodChannel(BluetoothConstants.frameBluetoothChannel);
      final status = await channel.invokeMethod<String>(
        'checkBluetoothPermission',
      );
      return status == 'granted';
    } catch (e) {
      _log.fine('iOS Bluetooth permission check failed: $e');
      return false;
    }
  }

  /// Starts FlutterBluePlus adapter listening, iOS restoration, and prefs load.
  Future<void> _startRuntimeIfNeeded() async {
    if (_runtimeStarted) {
      return;
    }

    if (!_isAppForegroundForBle()) {
      _log.info('Deferring BLE runtime until app is in foreground');
      _deferRuntimeUntilForeground = true;
      return;
    }

    if (!await _isIosBluetoothAuthorized()) {
      _log.info(
        'Bluetooth not authorized — skipping BLE runtime (no background prompts)',
      );
      _deferRuntimeUntilForeground = true;
      return;
    }

    _deferRuntimeUntilForeground = false;
    _runtimeStarted = true;

    _adapterStateSubscription?.cancel();
    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((s) {
      _log.info("Bluetooth adapter state changed: $s");

      if (!ref.mounted) {
        return;
      }

      if (s == BluetoothAdapterState.on) {
        ref.read(bluetoothStatusProvider.notifier).clearError();
        _safeUpdateState((st) => st.copyWith(errorMessage: null));
        return;
      }

      if (_scanner.isScanning) {
        scheduleMicrotask(() async {
          if (!ref.mounted) {
            return;
          }
          await stopScanning();
        });
      }
    }, onError: (e) => _log.fine("Error listening to adapter state: $e"));

    if (Platform.isIOS) {
      _iosBtManager.initializeRestoration(
        onRestore: (uuid) async {
          if (_isGlasslessBleBypass()) {
            _log.info(
              'Glassless mode — ignoring iOS state restoration for $uuid',
            );
            return;
          }
          if (!_canRunBleSessionSetup()) {
            _log.info(
              'Ignoring native onPeripheralRestored until logged in: $uuid',
            );
            return;
          }
          _log.info("iOS state restoration triggered for UUID: $uuid");
          _isReconnecting = true;
          await reconnectToLastDevice();
        },
      );
    }

    _initializeFromPreferences().then((_) async {
      _log.info("Initialized from preferences");
      if (_isGlasslessBleBypass()) {
        _log.info('Glassless mode — skipping startup BLE auto-reconnect');
        return;
      }
      if (!_canRunBleSessionSetup()) {
        _log.info('Deferring startup BLE auto-reconnect until logged in');
        return;
      }
      if (state.autoReconnectEnabled &&
          state.pairedDeviceId.isNotEmpty &&
          !_isReconnecting &&
          !isConnected) {
        await reconnectToLastDevice();
      }
    });
  }

  bool _isGlasslessBleBypass() => ref.read(glasslessModeNotifierProvider);

  /// True when the user has a valid session (includes onboarding, not only
  /// [AppAuthStatus.authenticated] after isUserOnboarded).
  bool _canRunBleSessionSetup() {
    return ref.read(appStateManagerProvider).isLoggedIn;
  }

  /// Drops a BLE link that connected before login/onboarding finished.
  Future<void> _releasePrematureBleConnection(String reason) async {
    _log.info('Releasing premature BLE connection: $reason');
    _connectionTimeoutTimer?.cancel();
    _countdownUpdateTimer?.cancel();
    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    final device = _connectedDevice;
    if (device != null) {
      try {
        await device.disconnect();
      } catch (e) {
        _log.fine('Disconnect during premature release: $e');
      }
    }
    _connectedDevice = null;
    _syncDeviceControllerBleLink(false);
    _isConnecting = false;
    _isReconnecting = false;
    _reconnector.cancel();

    if (!ref.mounted) {
      return;
    }

    final modalState = state.pairedDeviceId.isNotEmpty
        ? ModalDisplayState.offline
        : ModalDisplayState.disconnected;
    ref.read(bluetoothStatusProvider.notifier)
      ..setState(modalState)
      ..hide();

    _safeUpdateState(
      (s) => s.copyWith(
        connectedDevice: null,
        connectionState: s.pairedDeviceId.isNotEmpty
            ? BluetoothConnectionState.offline
            : BluetoothConnectionState.disconnected,
        isAutoReconnecting: false,
        reconnectAttempts: 0,
        isScanning: false,
        selectedDevice: null,
        errorMessage: null,
      ),
    );
  }

  /// Cancels scans/reconnect and drops any in-flight Halo link when entering
  /// Phone mode. Does not tear down LiveKit — [sessionTeardown] handles that.
  // ── Session / glassless abort ─────────────────────────────────

  Future<void> abortBleForPhoneMode() async {
    _log.info('Aborting BLE activity for Phone mode');
    _bumpBleConnectGeneration();
    _cancelBlePostConnectionSetup();
    _reconnector.cancel();
    _connectionTimeoutTimer?.cancel();
    _countdownUpdateTimer?.cancel();
    _stopIosReconnectPoll();
    try {
      await stopScanning();
    } catch (e) {
      _log.fine('Stop scan during Phone mode abort (non-fatal): $e');
    }

    _isReconnecting = false;

    // Suppress auto-reconnect until user explicitly reconnects in Halo mode.
    _safeUpdateState((s) => s.copyWith(userInitiatedDisconnect: true));
    if (state.pairedDeviceId.isNotEmpty) {
      try {
        await _prefs.saveDeviceDisconnectState(state.pairedDeviceId, true);
      } catch (e) {
        _log.fine('Persist phone-mode disconnect flag (non-fatal): $e');
      }
    }

    try {
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    } catch (e) {
      _log.fine('Enrollment cancel during Phone abort (non-fatal): $e');
    }

    final needsRelease =
        _isConnecting ||
        _isPerformingPostConnectionSetup ||
        _connectedDevice != null ||
        state.connectedDevice != null ||
        state.connectionState == BluetoothConnectionState.connecting ||
        state.connectionState == BluetoothConnectionState.checking ||
        state.connectionState == BluetoothConnectionState.connected ||
        state.connectionState == BluetoothConnectionState.uploading ||
        state.connectionState == BluetoothConnectionState.firmwareUpdating ||
        state.connectionState == BluetoothConnectionState.scanning;

    if (needsRelease) {
      try {
        await _releasePrematureBleConnection('phone mode switch').timeout(
          const Duration(seconds: 4),
          onTimeout: () {
            _log.warning('BLE release timed out during Phone mode abort');
          },
        );
      } catch (e) {
        _log.warning('BLE release during Phone mode abort (non-fatal): $e');
      }
      _connectedDevice = null;
      _syncDeviceControllerBleLink(false);
      _isConnecting = false;
      _isReconnecting = false;
      if (ref.mounted) {
        _safeUpdateState(
          (s) => s.copyWith(
            connectedDevice: null,
            connectionState: s.pairedDeviceId.isNotEmpty
                ? BluetoothConnectionState.offline
                : BluetoothConnectionState.disconnected,
            selectedDevice: null,
            isAutoReconnecting: false,
            reconnectAttempts: 0,
            isScanning: false,
            errorMessage: null,
            userInitiatedDisconnect: true,
          ),
        );
      }
    } else {
      _isConnecting = false;
    }

    if (!ref.mounted) {
      return;
    }

    ref
        .read(appStateManagerProvider.notifier)
        .updateBluetoothStatus(status: AppBluetoothStatus.disconnected);

    if (ref.mounted) {
      ref.read(bluetoothStatusProvider.notifier)
        ..setState(ModalDisplayState.idle)
        ..hide();
    }
  }

  /// Clears Phone-mode BLE suppress ([userInitiatedDisconnect]).
  ///
  /// [abortBleForPhoneMode] sets that flag so Halo does not auto-reconnect
  /// while Phone is active. Leaving Phone / post-OTA reconnect must clear it
  /// or scan/system-connect/OTA wait forever on "reconnecting".
  void clearPhoneModeBleSuppress() {
    if (!state.userInitiatedDisconnect) {
      return;
    }
    _log.info('Clearing Phone-mode BLE suppress (userInitiatedDisconnect)');
    _safeUpdateState((s) => s.copyWith(userInitiatedDisconnect: false));
    final id = state.pairedDeviceId;
    if (id.isNotEmpty) {
      unawaited(_prefs.clearDeviceDisconnectState(id));
    }
  }

  void _cancelBlePostConnectionSetup({bool preserveScriptUpload = false}) {
    _bleSetupEpoch++;
    _isPerformingPostConnectionSetup = false;
    ref
        .read(deviceControllerProvider.notifier)
        .cancelPostConnectionSetup(preserveScriptUpload: preserveScriptUpload);
  }

  bool _isBleDisconnectError(Object error) {
    if (error is TimeoutException) {
      return true;
    }
    final message = error.toString().toLowerCase();
    return message.contains('not connected') ||
        message.contains('device is disconnected') ||
        message.contains('fbp-code: 6');
  }

  void _abortBleSetupOnDisconnect() {
    if (!_isPerformingPostConnectionSetup) {
      return;
    }
    _log.info('Aborting in-flight BLE setup — link dropped');
    final scriptStatus = ref.read(deviceControllerProvider).scriptStatus;
    final preserveScriptUpload =
        DfuService.isHaloPostUpdateScriptPhase ||
        scriptStatus == ScriptUploadStatus.uploading ||
        scriptStatus == ScriptUploadStatus.error;
    _cancelBlePostConnectionSetup(preserveScriptUpload: preserveScriptUpload);
  }

  bool _shouldResumeSetupAfterInterrupt() {
    final scriptStatus = ref.read(deviceControllerProvider).scriptStatus;
    return DfuService.isAwaitingHaloPostUpdateReconnect ||
        scriptStatus == ScriptUploadStatus.uploading ||
        scriptStatus == ScriptUploadStatus.error;
  }

  /// Single delayed reconnect when script upload or post-update setup is interrupted.
  void _scheduleSetupReconnectAfterInterrupt() {
    if (!_shouldResumeSetupAfterInterrupt()) {
      return;
    }
    if (isConnected || _isConnecting) {
      return;
    }

    _haloPostUpdateReconnectRetryTimer?.cancel();
    _haloPostUpdateReconnectRetryTimer = Timer(const Duration(seconds: 4), () {
      _haloPostUpdateReconnectRetryTimer = null;
      if (!ref.mounted) {
        return;
      }
      if (isConnected || _isConnecting) {
        return;
      }
      if (!_shouldResumeSetupAfterInterrupt()) {
        return;
      }

      final haloPostUpdate = DfuService.isAwaitingHaloPostUpdateReconnect;
      _log.info(
        haloPostUpdate
            ? 'Halo post-update interrupted — retrying reconnect'
            : 'Script setup interrupted — retrying reconnect',
      );
      if (haloPostUpdate) {
        DfuService.updateToReconnectingPhase();
      }
      unawaited(
        reconnectToLastDevice(
          haloPostUpdate: haloPostUpdate,
          forceCancelInFlight: true,
        ),
      );
    });
  }

  /// Schedules one of [_replSetupRetryDelays] setup retries on the live link.
  /// Returns false once retries are spent so the caller shows the error.
  bool _scheduleReplSetupRetry(BrilliantDevice device) {
    if (_replSetupRetryCount >= _replSetupRetryDelays.length) {
      _log.warning(
        'REPL firmware check still failing after '
        '${_replSetupRetryDelays.length} setup retries — showing error',
      );
      _replSetupRetryCount = 0;
      return false;
    }
    final delay = _replSetupRetryDelays[_replSetupRetryCount];
    _replSetupRetryCount++;
    final deviceId = device.device.remoteId.str;
    _log.info(
      'REPL firmware check failed — retrying setup in ${delay.inSeconds}s '
      '($_replSetupRetryCount/${_replSetupRetryDelays.length})',
    );
    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: BluetoothConnectionState.checking,
        errorMessage: null,
      ),
    );

    _replSetupRetryTimer?.cancel();
    _replSetupRetryTimer = Timer(delay, () {
      _replSetupRetryTimer = null;
      if (!ref.mounted) {
        return;
      }
      if (_isPerformingPostConnectionSetup || _isConnecting) {
        return;
      }
      if (_isBleLinkDown() ||
          _connectedDevice?.device.remoteId.str != deviceId) {
        _log.info('REPL setup retry skipped — link changed');
        _replSetupRetryCount = 0;
        return;
      }
      unawaited(_performPostConnectionSetup(_connectedDevice!));
    });
    return true;
  }

  /// Halo left the Lua charging hold (button) after setup skipped script and
  /// firmware checks — verify now that the glasses are awake.
  Future<void> resumeSetupAfterChargingHold() async {
    final device = _connectedDevice ?? state.connectedDevice;
    if (device == null || !ref.mounted) {
      return;
    }
    if (_isPerformingPostConnectionSetup || _isConnecting || _isBleLinkDown()) {
      return;
    }
    _log.info('[BT] Charging hold ended — re-running post-connection setup');
    await _performPostConnectionSetup(device);
  }

  /// Update tapped on the firmware screen after the battery rule passed —
  /// re-run setup so the Halo OTA starts on the normal path (same post-update
  /// reconnect flow). The gate is checked again inside setup.
  Future<void> retryHaloFirmwareUpdateAfterBatteryGate() async {
    final device = _connectedDevice ?? state.connectedDevice;
    if (device == null || !ref.mounted) {
      return;
    }
    if (_isPerformingPostConnectionSetup || _isConnecting || _isBleLinkDown()) {
      _log.info('[OTA] update tap ignored — setup busy or link down');
      return;
    }
    _log.info('[OTA] battery ok — re-running setup to start Halo update');
    await _performPostConnectionSetup(device);
  }

  bool _isBleSetupEpochCurrent(int epoch) => epoch == _bleSetupEpoch;

  /// Stops LiveKit/VAS and drops the GATT link when auth clears (logout).
  ///
  /// Called from the auth listener and from [AppStateManager._runLogoutCleanup].
  /// Uses [disconnect] with `userInitiated: false` so the paired Halo can
  /// auto-reconnect for the next account on this phone.
  Future<void> releaseSessionOnLogout() async {
    unawaited(_startRuntimeIfNeeded());
    _log.info('Releasing BLE/LiveKit session on logout');

    try {
      await ref.read(liveKitControllerProvider.notifier).cleanup();
    } catch (e, st) {
      _log.fine('LiveKit cleanup on logout failed: $e', e, st);
    }

    final hasBleLink =
        _connectedDevice != null ||
        state.connectedDevice != null ||
        isConnected;

    if (hasBleLink) {
      await disconnect(userInitiated: false);
    }

    if (ref.mounted) {
      ref
          .read(appStateManagerProvider.notifier)
          .updateBluetoothStatus(status: AppBluetoothStatus.disconnected);
    }
  }

  Future<void> _reconcileLiveKitForCurrentUser() async {
    final userId = ref.read(appStateManagerProvider).userId;
    if (userId == null || !ref.mounted) {
      return;
    }

    final lkState = ref.read(liveKitControllerProvider);
    final expectedRoom = '$userId-room';
    final actualRoom = lkState.connectionDetails?.roomName;
    final staleRoom = actualRoom != null && actualRoom != expectedRoom;
    final hasLiveSession =
        lkState.device != null ||
        lkState.isCaptureSessionActive ||
        lkState.connectionDetails != null;

    if (staleRoom || (hasLiveSession && actualRoom == null)) {
      _log.info(
        'Stale LiveKit session after login '
        '(room=$actualRoom expected=$expectedRoom) — cleaning up',
      );
      await ref.read(liveKitControllerProvider.notifier).cleanup();
    }
  }

  Future<void> _resumeBleAfterAuthentication() async {
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }

    await _reconcileLiveKitForCurrentUser();

    final device = _connectedDevice ?? state.connectedDevice;
    if (device != null &&
        state.connectionState == BluetoothConnectionState.checking) {
      _log.info('Auth ready — resuming post-connection setup');
      ref
          .read(bluetoothStatusProvider.notifier)
          .setState(ModalDisplayState.checking);
      await _performPostConnectionSetup(device);
      return;
    }

    if (state.autoReconnectEnabled &&
        state.pairedDeviceId.isNotEmpty &&
        !isConnected &&
        !_isReconnecting) {
      _log.info('Auth ready — running deferred startup reconnect');
      await reconnectToLastDevice();
      return;
    }

    // Halo still linked after account switch — bind LiveKit to the new user.
    final linkedDevice = _connectedDevice ?? state.connectedDevice;
    if (linkedDevice != null && isConnected) {
      final userId = ref.read(appStateManagerProvider).userId;
      final expectedRoom = userId != null && userId.isNotEmpty
          ? '$userId-room'
          : null;
      final lkState = ref.read(liveKitControllerProvider);
      final boundRoom = lkState.connectionDetails?.roomName;
      if (expectedRoom != null && boundRoom != expectedRoom) {
        _log.info('Auth ready — initializing LiveKit for connected Halo');
        try {
          await ref
              .read(liveKitControllerProvider.notifier)
              .initialize(linkedDevice);
        } catch (e, st) {
          _log.warning('LiveKit init after account switch failed: $e', e, st);
        }
      }
    }
  }

  /// Closes the BT modal when Halo post-update reconnect cannot run (e.g. glassless).
  void abandonHaloPostUpdateReconnectWait(String reason) {
    if (!DfuService.isAwaitingHaloPostUpdateReconnect) {
      return;
    }
    _log.info('Abandoning Halo post-update reconnect wait: $reason');
    cancelHaloPostUpdateReconnect();
    DfuService.clearDfuTransition();
    _isReconnecting = false;
    _reconnector.cancel();
    if (!ref.mounted) {
      return;
    }
    ref.read(bluetoothStatusProvider.notifier).hide();
    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: s.pairedDeviceId.isNotEmpty
            ? BluetoothConnectionState.offline
            : BluetoothConnectionState.disconnected,
        isAutoReconnecting: false,
        reconnectAttempts: 0,
        isScanning: false,
        selectedDevice: null,
      ),
    );
  }

  // ============ Getters ============

  bool get isConnected =>
      state.connectionState == BluetoothConnectionState.connected &&
      state.connectedDevice != null;
  String get pairedDeviceId => state.pairedDeviceId;
  String get deviceName => state.deviceName;
  BluetoothControllerState get currentState => state;

  int get connectionTimeoutRemaining {
    if (state.connectionStartTime == null) {
      return state.connectionTimeoutSeconds;
    }

    final elapsed = DateTime.now()
        .difference(state.connectionStartTime!)
        .inSeconds;
    final remaining = state.connectionTimeoutSeconds - elapsed;
    final output = remaining > 0 ? remaining : 0;
    return output;
  }

  // ============ Initialization ============

  Future<void> _initializeFromPreferences() async {
    try {
      final pairedDeviceId = await _prefs.getPairedDevice();
      final autoReconnectEnabled = await _prefs.getGlobalAutoReconnectEnabled();

      if (pairedDeviceId != null && pairedDeviceId.isNotEmpty) {
        final deviceInHistory = await _prefs.findDeviceInHistory(
          pairedDeviceId,
        );
        final deviceName = deviceInHistory?.name ?? "Unknown Device";

        _safeUpdateState(
          (s) => s.copyWith(
            pairedDeviceId: pairedDeviceId,
            deviceName: deviceName,
            connectionState: BluetoothConnectionState.offline,
            autoReconnectEnabled: autoReconnectEnabled,
          ),
        );

        // Auto-reconnect (in .then below) already checks systemDevices first —
        // do not also call BrilliantBluetooth.reconnect here; it races and cancels.
      } else {
        _safeUpdateState(
          (s) => s.copyWith(autoReconnectEnabled: autoReconnectEnabled),
        );
      }

      _log.info(
        "Initialized from preferences - paired: $pairedDeviceId, autoReconnect: $autoReconnectEnabled",
      );
    } catch (error) {
      _log.severe("Error initializing from preferences: $error");
    }
  }

  Future<void> initializeFromPreferences() async {
    await _initializeFromPreferences();
  }

  void _setupDfuStateSubscription() {
    _dfuStateSubscription = DfuService.stateStream.listen((dfuState) {
      _safeUpdateState(
        (s) => s.copyWith(
          firmwareUpdateProgress: dfuState.firmwareUpdateProgress,
          currentFirmwarePhase: dfuState.currentFirmwarePhase,
          isDfuTransition: dfuState.isDfuTransition,
          originalDeviceId: dfuState.originalDeviceId,
          originalDeviceName: dfuState.originalDeviceName,
          dfuDeviceId: dfuState.dfuDeviceId,
          scanningForDfu: dfuState.scanningForDfu,
          connectionState: dfuState.isDfuTransition
              ? BluetoothConnectionState.firmwareUpdating
              : s.connectionState,
        ),
      );

      // Reflect DFU progress in modal when updating
      if (dfuState.isDfuTransition) {
        ref
            .read(bluetoothStatusProvider.notifier)
            .presentFirmwareUpdate(
              progress: dfuState.firmwareUpdateProgress,
              phase: dfuState.currentFirmwarePhase,
            );
      }
    });
  }
}
