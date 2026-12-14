part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Auto-reconnect, including the reconnect after a Halo firmware update.
mixin _BluetoothReconnectMixin
    on _$BluetoothController, BluetoothOperationsMixin {
  /// Staggered reconnect attempts after Halo mcumgr OTA (device reboot + test boot).
  static const List<Duration> _haloPostUpdateReconnectDelays = [
    Duration(seconds: 8),
    Duration(seconds: 20),
    Duration(seconds: 35),
    Duration(seconds: 50),
    Duration(seconds: 65),
    Duration(seconds: 80),
    Duration(seconds: 95),
    Duration(seconds: 110),
  ];

  // ============ Auto-Reconnect ============

  @override
  bool _isHaloPostUpdateDfuActive() {
    final dfuState = DfuService.currentState;
    return dfuState.isDfuTransition &&
        dfuState.originalDeviceType == BrilliantDeviceType.halo &&
        dfuState.firmwareUpdateProgress >= 1.0;
  }

  @override
  bool _isBleLinkDown() {
    final conn = state.connectionState;
    return conn == BluetoothConnectionState.disconnected ||
        conn == BluetoothConnectionState.offline ||
        conn == BluetoothConnectionState.error;
  }

  @override
  bool _isBleLinkDownDuringHaloPostUpdate() {
    if (!_isHaloPostUpdateDfuActive()) {
      return false;
    }
    return _isBleLinkDown();
  }

  @override
  void _syncDeviceControllerBleLink(bool connected) {
    ref.read(deviceControllerProvider.notifier).setBleLinkConnected(connected);
  }

  @override
  void _clearStaleBleLinkForHaloPostUpdateReconnect() {
    _connectedDevice = null;
    _syncDeviceControllerBleLink(false);
    _safeUpdateState(
      (s) => s.copyWith(
        connectedDevice: null,
        selectedDevice: null,
        connectionState: BluetoothConnectionState.firmwareUpdating,
        errorMessage: null,
      ),
    );
  }

  @override
  void cancelHaloPostUpdateReconnect() {
    for (final timer in _haloPostUpdateReconnectTimers) {
      timer.cancel();
    }
    _haloPostUpdateReconnectTimers.clear();
    _haloPostUpdateReconnectRetryTimer?.cancel();
    _haloPostUpdateReconnectRetryTimer = null;
    _deferredReconnectGateTimer?.cancel();
    _deferredReconnectGateTimer = null;
    // Invalidate any in-flight reconnect that was started by post-update timers.
    _reconnectRequestGeneration++;
  }

  /// Schedules staggered silent reconnects after Halo mcumgr OTA reboot.
  // ── Halo post-OTA reconnect ──────────────────────────────────

  void scheduleHaloPostUpdateReconnect() {
    cancelHaloPostUpdateReconnect();
    _clearStaleBleLinkForHaloPostUpdateReconnect();

    final attemptCount = _haloPostUpdateReconnectDelays.length;
    for (var i = 0; i < attemptCount; i++) {
      final delay = _haloPostUpdateReconnectDelays[i];
      final attemptNumber = i + 1;
      final isLastAttempt = i == attemptCount - 1;
      final timer = Timer(delay, () {
        if (!ref.mounted) {
          return;
        }
        if (!DfuService.isAwaitingHaloPostUpdateReconnect) {
          cancelHaloPostUpdateReconnect();
          return;
        }
        if (isConnected) {
          cancelHaloPostUpdateReconnect();
          return;
        }

        _log.info(
          'Halo post-update reconnect attempt $attemptNumber/$attemptCount',
        );
        if (attemptNumber == 1) {
          DfuService.updateToWaitingForReconnectPhase();
        } else {
          DfuService.updateToReconnectingPhase();
        }
        unawaited(reconnectToLastDevice(haloPostUpdate: true));

        if (isLastAttempt) {
          Timer(const Duration(seconds: 15), () {
            if (!ref.mounted) {
              return;
            }
            if (DfuService.isAwaitingHaloPostUpdateReconnect && !isConnected) {
              _log.warning(
                'Halo post-update reconnect exhausted — showing timeout',
              );
              DfuService.updateToReconnectionTimeout();
              cancelHaloPostUpdateReconnect();
            }
          });
        }
      });
      _haloPostUpdateReconnectTimers.add(timer);
    }
  }

  @override
  void _syncHaloDfuWaitUi() {
    final dfu = DfuService.currentState;
    _clearStaleBleLinkForHaloPostUpdateReconnect();
    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: BluetoothConnectionState.firmwareUpdating,
        errorMessage: null,
      ),
    );
    ref
        .read(bluetoothStatusProvider.notifier)
        .presentFirmwareUpdate(
          progress: dfu.firmwareUpdateProgress,
          phase: dfu.currentFirmwarePhase ?? 'Restarting device...',
        );
  }

  bool _shouldDeferReconnect() {
    if (_isPerformingPostConnectionSetup &&
        !DfuService.isAwaitingHaloPostUpdateReconnect) {
      _log.info('Deferring reconnect — post-connection setup in progress');
      return true;
    }

    final dfuState = DfuService.currentState;
    if (dfuState.isDfuTransition && dfuState.firmwareUpdateProgress < 1.0) {
      _log.info('Deferring reconnect — firmware update in progress');
      return true;
    }

    return false;
  }

  // ── Reconnect / auto-reconnect ───────────────────────────────

  @override
  Future<void> reconnectToLastDevice({
    bool haloPostUpdate = false,
    bool forceCancelInFlight = false,
  }) async {
    unawaited(_startRuntimeIfNeeded());
    // Do not reconnect to glasses while Glassless Mode is active
    if (_isGlasslessBleBypass()) {
      _log.info('Glassless mode active — skipping BLE reconnect');
      abandonHaloPostUpdateReconnectWait('glassless mode');
      return;
    }

    if (!_canRunBleSessionSetup()) {
      _log.info('Deferring BLE reconnect until user is logged in');
      return;
    }

    if (!haloPostUpdate && _shouldDeferReconnect()) {
      return;
    }

    if (state.pairedDeviceId.isEmpty) {
      _log.info("No paired device to reconnect to");
      return;
    }

    // Skip duplicate auto reconnect before claiming the gate (claiming would
    // bump generation and abort the in-flight attempt).
    if (_isReconnecting && !haloPostUpdate && !forceCancelInFlight) {
      _log.fine("Reconnection already in progress, skipping duplicate attempt");
      return;
    }

    // Single reconnect gate — supersede delayed siblings; force/halo cancel in-flight.
    final requestGen = _claimReconnectRequest(
      haloPostUpdate
          ? 'haloPostUpdate'
          : (forceCancelInFlight ? 'setupInterrupt' : 'auto'),
      cancelInFlight: haloPostUpdate || forceCancelInFlight,
    );

    if (haloPostUpdate) {
      _clearStaleBleLinkForHaloPostUpdateReconnect();
      // OTA reboot reconnect is intentional — never block on Phone-abort flag.
      clearPhoneModeBleSuppress();
    }

    // Avoid fighting with iOS periodic check while a reconnect is in progress
    _stopIosReconnectPoll();

    // Check if Bluetooth is on
    var adapterState = await _resolveAdapterStateNow();
    if (!_isReconnectRequestCurrent(requestGen)) {
      return;
    }
    if (adapterState != BluetoothAdapterState.on) {
      if (Platform.isAndroid) {
        try {
          _log.info("Attempting to turn on Bluetooth for reconnection...");
          await FlutterBluePlus.turnOn();
        } catch (e) {
          _log.warning("Failed to turn on Bluetooth: $e");
        }
      }

      // Give the adapter state a moment to propagate (e.g. user just toggled BT in Settings)
      try {
        await FlutterBluePlus.adapterState
            .where((s) => s == BluetoothAdapterState.on)
            .first
            .timeout(const Duration(seconds: 2));
      } catch (_) {}

      adapterState = await _resolveAdapterStateNow();
      if (!_isReconnectRequestCurrent(requestGen)) {
        return;
      }
      if (adapterState != BluetoothAdapterState.on) {
        _log.warning("Bluetooth is not enabled, skipping reconnection");
        const friendlyError = "Bluetooth is turned off";
        ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: s.pairedDeviceId.isNotEmpty
                ? BluetoothConnectionState.offline
                : BluetoothConnectionState.disconnected,
            errorMessage: friendlyError,
            isAutoReconnecting: false,
            reconnectAttempts: 0,
            isScanning: false,
            selectedDevice: null,
            connectedDevice: null,
          ),
        );
        ref
            .read(appStateManagerProvider.notifier)
            .updateBluetoothStatus(status: AppBluetoothStatus.disconnected);
        _reconnector.cancel();
        _isReconnecting = false;
        _isConnecting = false;
        return;
      }
    }

    if (!_isReconnectRequestCurrent(requestGen)) {
      return;
    }

    if (!haloPostUpdate && _isLinkedToPairedDevice()) {
      _log.fine(
        'Auto-reconnect skipped — already linked to ${state.pairedDeviceId}',
      );
      _reconnector.cancel();
      return;
    }

    _isReconnecting = true;
    _lastConnectionWasSilent = true;
    _log.info("Attempting reconnect to last device: ${state.pairedDeviceId}");

    try {
      final reconnectGen = _bleConnectGeneration;
      await _reconnector.attemptReconnect(
        pairedDeviceId: state.pairedDeviceId,
        autoReconnectEnabled: state.autoReconnectEnabled,
        userInitiatedDisconnect: state.userInitiatedDisconnect,
        shouldContinue: () =>
            ref.mounted &&
            _isReconnectRequestCurrent(requestGen) &&
            !_isGlasslessBleBypass() &&
            _isBleConnectGenCurrent(reconnectGen) &&
            !state.userInitiatedDisconnect,
      );
    } finally {
      _isReconnecting = false;
    }
  }

  /// Save paired device ID to preferences
  /// Used by DeviceController to persist device before reboot
  Future<void> savePairedDeviceId(String deviceId) async {
    _log.info("Saving paired device ID: $deviceId");
    await _prefs.savePairedDevice(deviceId);
    await _prefs.saveLastConnectedDevice(deviceId);
    _safeUpdateState((s) => s.copyWith(pairedDeviceId: deviceId));
  }

  /// Called from [DeviceController] via injected callback after Halo OTA succeeds.
  /// Must not be reached through [bluetoothControllerProvider] while BT owns setup.
  @override
  Future<void> _handleHaloFirmwareUpdateSucceeded(String deviceId) async {
    await savePairedDeviceId(deviceId);
    _log.info('Saved device ID before reboot: $deviceId');
    DfuService.updateToRestartingPhase();
    _log.info('Transitioning to restarting phase - modal will stay open');
    scheduleHaloPostUpdateReconnect();
  }

  @override
  Future<void> reconnectImmediately() async {
    unawaited(_startRuntimeIfNeeded());
    _log.info("Immediate reconnect requested");
    // Stop periodic system check while doing an explicit reconnect attempt
    _stopIosReconnectPoll();
    cancelHaloPostUpdateReconnect();
    final requestGen = _claimReconnectRequest('user', cancelInFlight: true);

    final adapterState = await _resolveAdapterStateNow();
    if (!_isReconnectRequestCurrent(requestGen)) {
      return;
    }
    if (adapterState != BluetoothAdapterState.on) {
      const friendlyError = "Bluetooth is turned off";
      ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: s.pairedDeviceId.isNotEmpty
              ? BluetoothConnectionState.offline
              : BluetoothConnectionState.disconnected,
          errorMessage: friendlyError,
          isAutoReconnecting: false,
          reconnectAttempts: 0,
          isScanning: false,
          selectedDevice: null,
          connectedDevice: null,
        ),
      );
      ref
          .read(appStateManagerProvider.notifier)
          .updateBluetoothStatus(status: AppBluetoothStatus.disconnected);
      _reconnector.cancel();
      _isReconnecting = false;
      _isConnecting = false;
      return;
    }

    // Cancel any ongoing auto-reconnect and reset ALL connection flags so
    // the upcoming connect() call is never blocked by a stale guard.
    _reconnector.cancel();
    _isReconnecting = false;
    _isConnecting = false;

    if (_isLinkedToPairedDevice()) {
      _log.info(
        'Immediate reconnect skipped — already linked to paired device',
      );
      return;
    }

    // Disconnect if still physically connected (ensures clean BLE state).
    if (state.connectionState == BluetoothConnectionState.connected ||
        state.connectedDevice != null) {
      _log.info("Disconnecting before reconnect to ensure clean state");
      await disconnect(userInitiated: false, clearPairing: false);
      // Give time for disconnect + any triggered auto-reconnect to fire,
      // then cancel again so we own the next connection attempt.
      await Future.delayed(const Duration(milliseconds: 500));
      if (!_isReconnectRequestCurrent(requestGen)) {
        return;
      }
      _reconnector.cancel();
      _isReconnecting = false;
      _isConnecting = false;
    }

    // Show connecting UI immediately. A user-initiated reconnect must not
    // inherit a silent auto-reconnect's flag, or setup never leaves this state.
    _lastConnectionWasSilent = false;
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.connecting);
    ref.read(settingsOverlayOpenProvider.notifier).open();

    // Reset flags that would cause attemptReconnect() to bail silently.
    _safeUpdateState(
      (s) => s.copyWith(
        userInitiatedDisconnect: false,
        isAutoReconnecting: false,
        reconnectAttempts: 0,
      ),
    );

    // Also clear LiveKit's manuallyDisconnected flag — the user is explicitly
    // requesting a reconnect, which overrides their earlier manual disconnect.
    // Without this, all LK recovery paths (_recoverLiveKitAfterBleReconnect,
    // _initializeLiveKitAfterBleSetup, _completePendingLiveKitInitIfNeeded)
    // silently bail on the manuallyDisconnected guard after BLE reconnects.
    if (ref.mounted) {
      ref.read(liveKitControllerProvider.notifier).clearManualDisconnect();
    }

    if (state.pairedDeviceId.isNotEmpty) {
      await _prefs.clearDeviceDisconnectState(state.pairedDeviceId);
    }

    final pairedId = state.pairedDeviceId;
    if (pairedId.isEmpty) {
      _log.warning("No paired device to reconnect to");
      ref
          .read(bluetoothStatusProvider.notifier)
          .setError("No paired device found");
      return;
    }

    // Direct scan + connect — bypass the Reconnector's auto-reconnect guards
    // (autoReconnectEnabled / userInitiatedDisconnect) which don't apply here.
    _log.info("Attempting reconnect to last device: $pairedId");
    try {
      // Fast path: already visible to iOS system
      final foundSystem = await checkForSystemConnectedDevices(
        autoConnect: true,
      );
      if (foundSystem) {
        _log.info("Reconnect successful via system-connected device");
        return;
      }

      // Slow path: quick scan
      _log.info("Quick scan for device: $pairedId");
      final scannedDevice = await _quickScanForDevice(pairedId);
      if (scannedDevice != null) {
        final connected = await connect(scannedDevice);
        if (!connected &&
            ref.read(bluetoothStatusProvider).displayState ==
                ModalDisplayState.connecting) {
          _log.warning("Immediate reconnect: connect() declined");
          ref
              .read(bluetoothStatusProvider.notifier)
              .setState(ModalDisplayState.offline);
        }
      } else {
        _log.warning("Device not found during immediate reconnect scan");
        const err =
            "Device not found. Make sure it is nearby and awake/powered on.";
        ref.read(bluetoothStatusProvider.notifier).setError(err);
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: BluetoothConnectionState.offline,
            errorMessage: err,
          ),
        );
      }
    } catch (e) {
      _log.severe("Immediate reconnect error: $e");
      final err = _getUserFriendlyErrorMessage(e);
      ref.read(bluetoothStatusProvider.notifier).setError(err);
      _isConnecting = false;
    }
  }

  Future<void> stopAutoReconnect() async {
    _log.info("Stopping auto-reconnect");
    _reconnector.cancel();

    _safeUpdateState(
      (s) => s.copyWith(isAutoReconnecting: false, reconnectAttempts: 0),
    );
  }

  Future<void> setAutoReconnectEnabled(bool enabled) async {
    _log.info("Setting auto-reconnect enabled: $enabled");

    await _prefs.setGlobalAutoReconnectEnabled(enabled);

    _safeUpdateState((s) => s.copyWith(autoReconnectEnabled: enabled));

    if (!enabled) {
      await stopAutoReconnect();
    }
  }
}
