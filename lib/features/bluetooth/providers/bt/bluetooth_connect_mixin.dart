part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Connecting and disconnecting, with short retries.
mixin _BluetoothConnectMixin
    on _$BluetoothController, BluetoothOperationsMixin {
  // ============ Connection ============

  /// Connect with short retries — brilliant_ble uses a ~3s internal timeout
  /// that can fire if GATT is not ready right after scan stop on iOS.
  Future<BrilliantDevice> _connectWithRetry(
    BrilliantScannedDevice device, {
    int maxAttempts = 3,
  }) async {
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      if (attempt > 1) {
        _log.info('BLE connect retry $attempt/$maxAttempts');
        await Future<void>.delayed(Duration(milliseconds: 350 * attempt));
      }
      try {
        return await BrilliantBluetooth.connect(device)
            .timeout(BluetoothConstants.connectionTimeout);
      } catch (e) {
        lastError = e;
        final errStr = e.toString().toLowerCase();
        final isTimeout = errStr.contains('timeout');
        if (!isTimeout || attempt >= maxAttempts) {
          rethrow;
        }
        _log.warning('BLE connect attempt $attempt timed out: $e');
      }
    }
    throw lastError ?? Exception('BLE connect failed');
  }

  // ── Connect / disconnect ─────────────────────────────────────

  @override
  Future<bool> connect(
    BrilliantScannedDevice device, {
    bool silent = false,
  }) async {
    unawaited(_startRuntimeIfNeeded());

    if (_isGlasslessBleBypass()) {
      _log.info('Phone mode active — ignoring connect request');
      return false;
    }

    final targetId = device.device.remoteId.str;
    if (_isLinkedToPairedDevice(deviceId: targetId)) {
      _log.info(
        'Already linked to ${device.device.advName} — skipping duplicate connect',
      );
      return true;
    }

    // Prevent concurrent connections
    if (_isConnecting) {
      _log.warning(
        "Connection already in progress, ignoring duplicate request",
      );
      return false;
    }

    _reconnector.cancel();
    _isReconnecting = false;
    _isConnecting = true;
    final connectGen = _bumpBleConnectGeneration();

    try {
      _log.info(
        "=== Starting connection flow for ${device.device.advName} ===",
      );

      // Stop scanning first
      await stopScanning();
      if (!_isBleConnectGenCurrent(connectGen) || _isGlasslessBleBypass()) {
        _log.info('Connect aborted after scan stop (stale/phone mode)');
        _isConnecting = false;
        return false;
      }

      // iOS GATT needs a brief settle after scan stop before connect.
      if (Platform.isIOS) {
        await Future<void>.delayed(const Duration(milliseconds: 400));
      }
      if (!_isBleConnectGenCurrent(connectGen) || _isGlasslessBleBypass()) {
        _log.info('Connect aborted after iOS settle (stale/phone mode)');
        _isConnecting = false;
        return false;
      }

      _lastConnectionWasSilent = silent;

      if (!silent) {
        ref
            .read(bluetoothStatusProvider.notifier)
            .setState(ModalDisplayState.connecting);
        ref.read(settingsOverlayOpenProvider.notifier).open();
        ref.read(bleConnectionSoundServiceProvider).playConnecting();
      }

      // Update UI state — allow OS bond prompts enough time before abort.
      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: BluetoothConnectionState.connecting,
          selectedDevice: device,
          errorMessage: null,
          userInitiatedDisconnect: false,
          connectionStartTime: DateTime.now(),
          connectionTimeoutSeconds: BluetoothConstants.bondingTimeout.inSeconds,
        ),
      );

      // Start connection timeout countdown
      _startConnectionTimeoutCountdown();

      _log.info("Connecting via platform manager");

      final connectedDevice = await _connectWithRetry(device);

      if (!_isBleConnectGenCurrent(connectGen) || _isGlasslessBleBypass()) {
        _log.info('Ignoring connect success — stale gen or phone mode');
        try {
          await connectedDevice.disconnect();
        } catch (_) {}
        _isConnecting = false;
        return false;
      }

      // Connection successful
      _log.info("=== Connection successful ===");

      // Give BLE notifications time to settle after service discovery.
      _log.info('Waiting for BLE notifications to settle');
      await Future.delayed(const Duration(milliseconds: 200));

      if (!_isBleConnectGenCurrent(connectGen) || _isGlasslessBleBypass()) {
        _log.info('Ignoring post-connect settle — stale gen or phone mode');
        try {
          await connectedDevice.disconnect();
        } catch (_) {}
        _isConnecting = false;
        return false;
      }

      // Cancel timeout timer
      _connectionTimeoutTimer?.cancel();
      _countdownUpdateTimer?.cancel();

      // Store connected device reference
      _connectedDevice = connectedDevice;
      _syncDeviceControllerBleLink(true);

      // Set up connection state monitoring via frame_ble stream
      _connectionSubscription = connectedDevice.connectionState.listen(
        (event) => _handleConnectionStateChange(event.state, event),
        onError: (error) => _log.severe("Connection monitoring error: $error"),
      );

      // iOS-specific: Save peripheral for state restoration
      if (Platform.isIOS) {
        final deviceId = connectedDevice.device.remoteId.toString();
        await _iosBtManager.savePeripheralIdentifier(
          deviceId,
          name: device.device.advName,
        );
        _log.info("iOS: Saved peripheral $deviceId for state restoration");
      }

      ref.read(deviceControllerProvider.notifier).markConnectionSetupPending();

      if (!silent) {
        ref
            .read(bluetoothStatusProvider.notifier)
            .setState(ModalDisplayState.checking);
      }

      // Update state
      _safeUpdateState(
        (s) => s.copyWith(
          connectedDevice: connectedDevice,
          connectionState: BluetoothConnectionState.checking,
          deviceName: device.device.advName,
          lastConnectionTime: DateTime.now(),
        ),
      );

      // Save to preferences
      final deviceId = connectedDevice.device.remoteId.toString();
      await _prefs.saveNewPairedDevice(
        deviceId: deviceId,
        deviceName: device.device.advName,
        macAddress: deviceId,
      );

      _safeUpdateState((s) => s.copyWith(pairedDeviceId: deviceId));

      if (_isGlasslessBleBypass()) {
        _log.info('Phone mode enabled during connect — releasing BLE');
        await _releasePrematureBleConnection('phone mode during connect');
        _isConnecting = false;
        return false;
      }

      // Perform post-connection setup
      await _performPostConnectionSetup(connectedDevice);

      // Re-affirm connected after setup — duplicate BLE connected events during
      // LiveKit initialize() can leave UI stuck on "Connecting...".
      if (_isLinkedToPairedDevice(deviceId: targetId) &&
          state.connectionState != BluetoothConnectionState.error) {
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: BluetoothConnectionState.connected,
            errorMessage: null,
          ),
        );
      }

      _isConnecting = false;
      return true;
    } catch (error) {
      _log.severe("Connection failed: $error");

      _connectionTimeoutTimer?.cancel();
      _countdownUpdateTimer?.cancel();

      // Determine mapping for Android GATT errors / timeouts -> Offline/Disconnected
      final errStr = error.toString().toLowerCase();
      final isGatt133or147 = errStr.contains('133') || errStr.contains('147');
      final isTimeout = errStr.contains('timeout');
      final isDisconnectedDuringServiceDiscovery =
          errStr.contains('discoverservices') &&
          (errStr.contains('device is disconnected') ||
              errStr.contains('disconnected') ||
              errStr.contains('fbp-code: 6'));

      if ((Platform.isAndroid && (isGatt133or147 || isTimeout)) ||
          isDisconnectedDuringServiceDiscovery) {
        // Perform GATT cleanup/backoff hint and reflect Offline/Disconnected instead of Error
        if (Platform.isAndroid) {
          try {
            await _androidBtManager.handleGattError(error);
          } catch (_) {}
        }

        final mappedConn = state.pairedDeviceId.isNotEmpty
            ? BluetoothConnectionState.offline
            : BluetoothConnectionState.disconnected;
        final mappedModal = state.pairedDeviceId.isNotEmpty
            ? ModalDisplayState.offline
            : ModalDisplayState.disconnected;

        ref.read(bluetoothStatusProvider.notifier).setState(mappedModal);
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: mappedConn,
            connectedDevice: null,
            selectedDevice: null,
            errorMessage: _getUserFriendlyErrorMessage(error),
          ),
        );
      } else {
        // Fallback: show as error
        final friendlyError = _getUserFriendlyErrorMessage(error);
        ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
        _safeUpdateState(
          (s) => s.copyWith(
            connectionState: BluetoothConnectionState.error,
            errorMessage: friendlyError,
          ),
        );
      }

      _isConnecting = false;
      return false;
    }
  }

  @override
  Future<void> disconnect({
    bool userInitiated = false,
    bool clearPairing = false,
  }) async {
    unawaited(_startRuntimeIfNeeded());
    try {
      _log.info(
        "Disconnecting (userInitiated: $userInitiated, clearPairing: $clearPairing)",
      );

      // Play while BLE may still be up (Halo LC3 needs an active link).
      _playBleDisconnectSound();

      // Cancel timers (including periodic system check)
      _connectionTimeoutTimer?.cancel();
      _countdownUpdateTimer?.cancel();
      _stopIosReconnectPoll();
      _reconnector.cancel();
      _pendingLiveKitInitDevice = null;

      // Update state first
      _safeUpdateState(
        (s) => s.copyWith(userInitiatedDisconnect: userInitiated),
      );

      // Save disconnect state to preferences
      if (state.pairedDeviceId.isNotEmpty) {
        await _prefs.saveDeviceDisconnectState(
          state.pairedDeviceId,
          userInitiated,
        );
      }

      // Stop LiveKit when user manually disconnects BLE
      if (userInitiated) {
        try {
          await ref.read(liveKitControllerProvider.notifier).cleanup();
        } catch (e) {
          _log.fine('LiveKit cleanup on BLE disconnect failed: $e');
        }
      }

      // Calculate new connection state
      final newConnectionState =
          state.pairedDeviceId.isNotEmpty && !clearPairing
          ? BluetoothConnectionState.offline
          : BluetoothConnectionState.disconnected;

      // Update state IMMEDIATELY (BEFORE BLE disconnect)
      // This ensures UI reflects disconnected state before async BLE operations complete
      _safeUpdateState(
        (s) => s.copyWith(
          connectionState: newConnectionState,
          connectedDevice: null, // Critical: Clear device reference FIRST
          selectedDevice: null,
          errorMessage: null,
        ),
      );

      // Set modal state explicitly - update state then hide if user initiated
      if (userInitiated) {
        // Update display state BEFORE hiding to prevent stale state
        final modalState = state.pairedDeviceId.isNotEmpty && !clearPairing
            ? ModalDisplayState.offline
            : ModalDisplayState.disconnected;
        ref.read(bluetoothStatusProvider.notifier).setState(modalState);
        ref.read(bluetoothStatusProvider.notifier).hide();
      } else {
        final modalState = state.pairedDeviceId.isNotEmpty && !clearPairing
            ? ModalDisplayState.offline
            : ModalDisplayState.disconnected;
        ref.read(bluetoothStatusProvider.notifier).setState(modalState);
      }

      // NOW perform BLE-level disconnect
      if (_connectedDevice != null) {
        await _connectedDevice!.disconnect();
      }

      // Cancel connection subscription
      await _connectionSubscription?.cancel();
      _connectionSubscription = null;

      // Clear iOS saved peripheral if requested
      if (clearPairing && Platform.isIOS) {
        await BluetoothRestorationService.instance.clearSavedPeripheral();
        _log.info("iOS: Cleared saved peripheral on disconnect");
      }

      // Clear connected device reference
      _connectedDevice = null;
      _syncDeviceControllerBleLink(false);

      // Clear pairing data if requested
      if (clearPairing) {
        await _prefs.clearDeviceData(state.pairedDeviceId);
        _safeUpdateState((s) => s.copyWith(pairedDeviceId: "", deviceName: ""));
      }

      // Start periodic system check if disconnected but not user-initiated (iOS sleep detection)
      if (!userInitiated &&
          state.autoReconnectEnabled &&
          newConnectionState == BluetoothConnectionState.offline) {
        _startIosReconnectPoll();
      }

      if (ref.mounted) {
        ref.read(standbyCoordinatorProvider.notifier).reset();
        _log.fine('[BT] Standby coordinator reset on disconnect');
      }

      _log.info("Disconnected successfully");
    } catch (error) {
      _log.warning("Error during disconnect: $error");
    }
  }

  /// Settings Device tap: leave NOA, then BLE, no auto-reconnect.
  Future<void> disconnectDeviceUserInitiated() async {
    try {
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    } catch (_) {}
    await disconnect(userInitiated: true);
  }

  /// Settings Device tap while Connecting/Checking: abort GATT + any LiveKit join.
  Future<void> cancelDeviceConnecting() async {
    try {
      ref.read(speakerEnrollmentGateProvider.notifier).cancelAwaiting();
    } catch (_) {}
    try {
      await ref.read(liveKitControllerProvider.notifier).cancelNoaConnecting();
    } catch (e) {
      _log.fine('NOA cancel during device connect cancel (non-fatal): $e');
    }
    await cancelConnection();
  }

  /// Settings Device tap on Offline: intentional reconnect (clears suppress).
  Future<void> reconnectDeviceUserInitiated() async {
    if (_isGlasslessBleBypass()) {
      _log.info('Phone mode — ignoring Device reconnect tap');
      return;
    }
    await reconnectImmediately();
  }

  /// Settings Device tap on Disconnected: start pairing scan.
  Future<void> startDevicePairingScan() async {
    if (_isGlasslessBleBypass()) {
      _log.info('Phone mode — ignoring Device scan tap');
      return;
    }
    await startScanning();
  }
}
