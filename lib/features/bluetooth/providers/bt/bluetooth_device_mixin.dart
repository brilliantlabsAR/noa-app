part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// System-paired devices, forgetting a device, upload progress, device
/// activity, error messages and cancelling a connection.
mixin _BluetoothDeviceMixin on _$BluetoothController, BluetoothOperationsMixin {
  // ============ System Device Management ============

  // ── System-paired discovery ──────────────────────────────────

  @override
  Future<bool> checkForSystemConnectedDevices({bool autoConnect = true}) async {
    _log.info(
      "Checking for system-connected devices (autoConnect: $autoConnect)",
    );

    if (_isGlasslessBleBypass()) {
      _log.fine('Glassless mode — skipping system-connected device check');
      return false;
    }

    if (_isIosReconnectPollInFlight) {
      _log.fine("System device check already in progress; skipping");
      return false;
    }

    // Logged out: a connect here is released at once by post-connection
    // setup, and the periodic check reconnects ~2 s later — a loop.
    if (!_canRunBleSessionSetup()) {
      _log.fine('System device check skipped — not logged in');
      return false;
    }

    if (state.pairedDeviceId.isEmpty) {
      return false;
    }

    _isIosReconnectPollInFlight = true;
    try {
      return await BluetoothDeviceManager.checkForSystemConnectedDevice(
        state.pairedDeviceId,
        autoConnect: autoConnect,
        onDeviceFound: (device, deviceId) async {
          _log.info("System device found and connected: $deviceId");

          // Ensure connection monitoring is established for system-connected device
          await _connectionSubscription?.cancel();
          _connectedDevice = device;
          _syncDeviceControllerBleLink(true);
          _connectionSubscription = device.connectionState.listen(
            (event) => _handleConnectionStateChange(event.state, event),
            onError: (error) =>
                _log.severe("Connection monitoring error: $error"),
          );

          _safeUpdateState(
            (s) => s.copyWith(
              connectedDevice: device,
              connectionState: BluetoothConnectionState.checking,
              lastConnectionTime: DateTime.now(),
            ),
          );

          ref
              .read(deviceControllerProvider.notifier)
              .markConnectionSetupPending();
          await _performPostConnectionSetup(device);
        },
      );
    } finally {
      _isIosReconnectPollInFlight = false;
    }
  }

  Future<bool> detectSystemPairedDevices({bool autoConnect = true}) async {
    _log.info("Detecting system-paired devices (autoConnect: $autoConnect)");

    return await BluetoothDeviceManager.detectSystemPairedDevices(
      autoConnect: autoConnect,
    );
  }

  Future<bool> scanForSystemPairedDevices({bool autoConnect = true}) async {
    _log.info("Scanning for system-paired devices (autoConnect: $autoConnect)");

    return await BluetoothDeviceManager.scanForSystemPairedDevices(
      autoConnect: autoConnect,
      onDeviceFound: (device, deviceId) async {
        _log.info("System device found via scan: $deviceId");

        // Ensure connection monitoring is established for system-connected device
        await _connectionSubscription?.cancel();
        _connectedDevice = device;
        _syncDeviceControllerBleLink(true);
        _connectionSubscription = device.connectionState.listen(
          (event) => _handleConnectionStateChange(event.state, event),
          onError: (error) =>
              _log.severe("Connection monitoring error: $error"),
        );

        _safeUpdateState(
          (s) => s.copyWith(
            connectedDevice: device,
            connectionState: BluetoothConnectionState.checking,
            pairedDeviceId: deviceId,
            deviceName: device.device.advName,
            lastConnectionTime: DateTime.now(),
          ),
        );

        await BluetoothDeviceManager.saveDeviceToPreferences(
          deviceId,
          device.device.advName,
        );
        await _performPostConnectionSetup(device);
      },
      onStateUpdate: (connectionState) {
        _safeUpdateState((s) => s.copyWith(connectionState: connectionState));
      },
      onDevicesUpdate: (devices) {
        _safeUpdateState((s) => s.copyWith(discoveredDevices: devices));
      },
    );
  }

  // ============ Device Management ============

  // ── Forget / reset pairing ───────────────────────────────────

  Future<void> forgetDevice() async {
    unawaited(_startRuntimeIfNeeded());
    _log.info("Forgetting paired device");

    if (state.connectedDevice != null) {
      await disconnect(userInitiated: true, clearPairing: true);
    }

    await _prefs.clearDeviceData(state.pairedDeviceId);

    // Set modal to disconnected (keep modal open for better UX)
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.disconnected);

    _safeUpdateState(
      (s) => s.copyWith(
        pairedDeviceId: "",
        deviceName: "",
        connectionState: BluetoothConnectionState.disconnected,
        connectedDevice: null,
        selectedDevice: null,
        errorMessage: null,
        userInitiatedDisconnect: false,
      ),
    );

    _log.info("Device forgotten successfully");
  }

  Future<void> resetBluetoothPairing() async {
    _log.info("Resetting Bluetooth pairing");

    await disconnect(userInitiated: true, clearPairing: true);
    await _prefs.resetAllBluetoothPreferences();

    _safeUpdateState((s) => const BluetoothControllerState());

    _log.info("Bluetooth pairing reset complete");
  }

  /// Get diagnostic information for debugging Bluetooth issues
  ///
  /// Returns a map containing:
  /// - pairedDeviceId: The ID of the currently paired device
  /// - deviceName: The name of the paired device
  /// - connectionState: Current connection state
  /// - isConnected: Boolean indicating if device is connected
  /// - isAutoReconnecting: Whether auto-reconnect is in progress
  /// - reconnectAttempts: Number of reconnect attempts made
  /// - autoReconnectEnabled: Global auto-reconnect setting
  /// - lastConnectionTime: Timestamp of last successful connection
  /// - lastActivityTime: Timestamp of last device activity
  /// - errorMessage: Current error message if any
  /// - consecutiveFailures: Number of consecutive connection failures
  /// - suspectedDeviceReset: Whether device reset is suspected
  /// - userInitiatedDisconnect: Whether last disconnect was user-initiated
  /// - isScanning: Whether currently scanning for devices
  /// - discoveredDevicesCount: Number of devices discovered in current scan
  Map<String, dynamic> getPairingDiagnostics() {
    _log.fine("Generating pairing diagnostics");

    return {
      'pairedDeviceId': state.pairedDeviceId,
      'deviceName': state.deviceName,
      'connectionState': state.connectionState.toString(),
      'isConnected': isConnected,
      'isAutoReconnecting': state.isAutoReconnecting,
      'reconnectAttempts': state.reconnectAttempts,
      'autoReconnectEnabled': state.autoReconnectEnabled,
      'lastConnectionTime': state.lastConnectionTime?.toIso8601String(),
      'lastActivityTime': state.lastActivityTime?.toIso8601String(),
      'errorMessage': state.errorMessage,
      'consecutiveFailures': state.consecutiveFailures,
      'suspectedDeviceReset': state.suspectedDeviceReset,
      'userInitiatedDisconnect': state.userInitiatedDisconnect,
      'isScanning': state.isScanning,
      'discoveredDevicesCount': state.discoveredDevices.length,
      'currentMTU': state.currentMTU,
      'firmwareUpdateProgress': state.firmwareUpdateProgress,
      'currentFirmwarePhase': state.currentFirmwarePhase,
    };
  }

  // ============ Upload Progress ============

  void updateUploadProgress(double progress) {
    _safeUpdateState(
      (s) => s.copyWith(
        uploadProgress: progress,
        connectionState: progress > 0 && progress < 1.0
            ? BluetoothConnectionState.uploading
            : s.connectionState,
      ),
    );

    // Drive modal progress for script uploads
    final status = ref.read(bluetoothStatusProvider.notifier);
    if (progress > 0 && progress < 1.0) {
      status.setState(ModalDisplayState.scriptUploading);
      status.setProgress(progress, 'Uploading scripts...');
    } else if (progress >= 1.0) {
      status.setProgress(1.0, 'Upload complete');
    }
  }

  void updateConnectionState(BluetoothConnectionState newState) {
    _safeUpdateState((s) => s.copyWith(connectionState: newState));
  }

  // ============ Device Activity Tracking ============

  @override
  void recordDeviceActivity() {
    _safeUpdateState((s) => s.copyWith(lastActivityTime: DateTime.now()));
  }

  // ============ Error Handling ============

  /// Convert technical error messages to user-friendly messages
  @override
  String _getUserFriendlyErrorMessage(dynamic error) {
    final errorStr = error.toString().toLowerCase();

    if (BluetoothConstants.isIncompleteServicesError(errorStr)) {
      return BluetoothConstants.incompleteServicesUserMessage;
    }

    if (errorStr.contains('failed to exit power save mode')) {
      return "The device is in power save mode. Wake it (tap it) and try again.";
    }

    // Lua startup / post-connection bootstrap failed
    if (errorStr.contains('timeout waiting for startup message') ||
        errorStr.contains('lua app failed to start after script upload')) {
      return "Device connected, but the app didn’t start in time. Keep the device awake and try again.";
    }

    // BLE link is up but the glasses' on-device REPL/firmware isn't answering
    // (firmware hung or crashed — often after a hardware fault). The generic
    // "connection timed out" below would be misleading, so report it clearly.
    if (errorStr.contains('waiting for string response') ||
        errorStr.contains('repl firmware check failed') ||
        errorStr.contains('firmware version from repl')) {
      return "Your glasses connected but aren’t responding. Restart your Halo, keep it awake, then try again.";
    }

    // Device disconnected during service discovery (fbp-code: 6)
    if (errorStr.contains('discoverservices') &&
        (errorStr.contains('device is disconnected') ||
            errorStr.contains('fbp-code: 6') ||
            errorStr.contains('disconnected'))) {
      return "Device disconnected during connection. Make sure the device is awake and nearby, then try again. (You can also restart your Halo device.)";
    }

    // Android createBond failed with fbp-code:6 (Device is disconnected)
    if (Platform.isAndroid &&
        errorStr.contains('createbond') &&
        (errorStr.contains('fbp-code: 6') ||
            errorStr.contains('device is disconnected'))) {
      return "Pairing failed because the device disconnected. Make sure the device is awake and nearby, then try again.";
    }

    // GATT errors 133/147 - Android-specific errors
    if ((errorStr.contains('gatt') || errorStr.contains('status')) &&
        (errorStr.contains('133') || errorStr.contains('147'))) {
      // Check if retries were exhausted
      if (errorStr.contains('after') && errorStr.contains('attempts')) {
        return "Connection failed after multiple attempts. Please restart Bluetooth and try again.";
      }
      // Still retrying
      return "Connection failed. Retrying...";
    }

    // Generic timeout
    if (errorStr.contains('timeout')) {
      return BluetoothConstants.connectTimeoutUserMessage;
    }

    // Generic fallback - check if error is already user-friendly
    if (errorStr.contains('connection failed') ||
        errorStr.contains('please try again')) {
      return error.toString();
    }

    // Default fallback
    return "Connection failed. Please try again.";
  }

  void clearError() {
    ref.read(bluetoothStatusProvider.notifier).clearError();
    _safeUpdateState((s) => s.copyWith(errorMessage: null));
  }

  @override
  Future<void> handleConnectionTimeout() async {
    _log.warning("Connection timeout - cancelling connection");

    // Timeout path: also run Android GATT cleanup (5s settle) so a half-open
    // link cannot leave Halo frozen / unscannable until hard reset.
    await cancelConnection(runAndroidGattCleanup: true);
    // Treat as Offline/Disconnected (not Error). cancelConnection() already
    // updated controller + modal states appropriately.
    _safeUpdateState(
      (s) => s.copyWith(
        errorMessage: BluetoothConstants.connectTimeoutUserMessage,
      ),
    );
  }

  /// Tear down an in-flight or half-open BLE link.
  ///
  /// Critical when [BrilliantBluetooth.connect] is still awaiting: `_connectedDevice`
  /// is null until connect returns, but `selectedDevice.device` may already hold
  /// a live GATT/bond. Cancelling UI without disconnecting leaves Halo half-open
  /// (idle rainbow SpeechLayout) and can brick advertising until hard reset.
  Future<void> _teardownInFlightBleLink({
    required String reason,
    bool runAndroidGattCleanup = false,
  }) async {
    _log.info('Tearing down in-flight BLE link ($reason)');

    final brilliant = _connectedDevice;
    final scanned = state.selectedDevice;

    await _connectionSubscription?.cancel();
    _connectionSubscription = null;

    if (brilliant != null) {
      try {
        await brilliant.disconnect();
      } catch (e) {
        _log.fine('BrilliantDevice disconnect during teardown: $e');
      }
    } else if (scanned != null) {
      try {
        await scanned.device.disconnect();
      } catch (e) {
        _log.fine('FlutterBluePlus disconnect during teardown: $e');
      }
    }

    _connectedDevice = null;
    _syncDeviceControllerBleLink(false);

    if (runAndroidGattCleanup && Platform.isAndroid) {
      try {
        _log.info('Android: GATT cleanup after connect abort');
        await _androidBtManager.performGattCleanup();
      } catch (e) {
        _log.warning('Android GATT cleanup during teardown: $e');
      }
    }
  }

  @override
  Future<void> cancelConnection({bool runAndroidGattCleanup = false}) async {
    _log.info("Cancelling connection");

    _bumpBleConnectGeneration();
    _connectionTimeoutTimer?.cancel();
    _countdownUpdateTimer?.cancel();
    _reconnector.cancel();
    _cancelBlePostConnectionSetup();

    await _teardownInFlightBleLink(
      reason: 'cancelConnection',
      runAndroidGattCleanup: runAndroidGattCleanup,
    );

    // Update modal state to reflect cancelled connection
    final newModalState = state.pairedDeviceId.isNotEmpty
        ? ModalDisplayState.offline
        : ModalDisplayState.disconnected;
    ref.read(bluetoothStatusProvider.notifier).setState(newModalState);

    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: state.pairedDeviceId.isNotEmpty
            ? BluetoothConnectionState.offline
            : BluetoothConnectionState.disconnected,
        connectedDevice: null,
        selectedDevice: null,
        errorMessage: null,
        userInitiatedDisconnect: true,
        isAutoReconnecting: false,
      ),
    );

    _isConnecting = false;
    _isReconnecting = false;
  }

  Future<void> performGattCleanup() async {
    if (!Platform.isAndroid) {
      return; // Only needed on Android
    }

    try {
      _log.info("Android: Performing active GATT cleanup to resolve error 133");

      // Cancel any active connection monitoring
      await _connectionSubscription?.cancel();
      _connectionSubscription = null;

      // Delegate cleanup to Android manager (uses default 5s delay)
      await _androidBtManager.performGattCleanup();
      _log.info("Android: Completed GATT cleanup delay");
    } catch (error) {
      _log.warning("Error during GATT cleanup: $error");
      // Don't throw - cleanup is best effort
    }
  }
}
