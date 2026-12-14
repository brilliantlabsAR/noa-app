part of 'package:noa/features/bluetooth/providers/bluetooth_controller.dart';

/// Scanning: BLE discovery, system-connected Halo lookup during a scan,
/// start and stop.
mixin _BluetoothScanMixin on _$BluetoothController, BluetoothOperationsMixin {
  // ============ Scanning ============

  StreamSubscription<BrilliantScannedDevice> _subscribeScanDiscovery(
    Stream<BrilliantScannedDevice> stream,
  ) {
    return stream.listen(
      (device) {
        final updatedList = [...state.discoveredDevices];

        final existingIndex = updatedList.indexWhere(
          (d) => d.device.remoteId == device.device.remoteId,
        );

        if (existingIndex >= 0) {
          updatedList[existingIndex] = device;
        } else {
          updatedList.add(device);
        }

        _safeUpdateState((s) => s.copyWith(discoveredDevices: updatedList));
      },
      onError: (error) {
        _log.warning("Scan error: $error");

        final friendlyError = _getUserFriendlyErrorMessage(error);

        ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);

        _safeUpdateState(
          (s) => s.copyWith(errorMessage: friendlyError, isScanning: false),
        );
      },
      onDone: () {
        _log.info('Scan completed');
        // A scan started while Halo stays linked (system-device lookup,
        // Settings scan UI) must not mark the live link offline: that sent
        // onboarding back to Scan with the Halo still connected.
        if (_isLinkedToPairedDevice()) {
          _log.info('Scan ended with Halo still linked — staying connected');
          _safeUpdateState(
            (s) => s.copyWith(
              isScanning: false,
              connectionState: BluetoothConnectionState.connected,
            ),
          );
          return;
        }
        if (_scanner.endedDueToMaxDuration) {
          const friendlyError =
              'No Halo found nearby. Check Bluetooth is on and your glasses are awake.';
          ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
          _safeUpdateState(
            (s) => s.copyWith(
              isScanning: false,
              errorMessage: friendlyError,
              connectionState: s.pairedDeviceId.isNotEmpty
                  ? BluetoothConnectionState.offline
                  : BluetoothConnectionState.disconnected,
            ),
          );
          return;
        }
        _safeUpdateState(
          (s) => s.copyWith(
            isScanning: false,
            connectionState: state.pairedDeviceId.isNotEmpty
                ? BluetoothConnectionState.offline
                : BluetoothConnectionState.disconnected,
          ),
        );
      },
    );
  }

  void _presentScanningUi({bool clearDiscovered = true}) {
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.scanning);
    ref.read(settingsOverlayOpenProvider.notifier).open();
    _safeUpdateState(
      (s) => s.copyWith(
        connectionState: BluetoothConnectionState.scanning,
        isScanning: true,
        errorMessage: null,
        discoveredDevices: clearDiscovered ? [] : s.discoveredDevices,
      ),
    );
  }

  /// Ensures the SDK scan stream is live and this controller is subscribed.
  Future<void> _ensureBleDiscoveryActive() async {
    if (_scanSubscription != null &&
        _scanner.isScanning &&
        _scanner.stream != null) {
      _log.fine('BLE discovery already active');
      return;
    }

    if (_scanner.isScanning) {
      _log.warning(
        'Scanner marked active without listener — resetting before rescan',
      );
      await _scanner.reset();
    }

    await _scanSubscription?.cancel();
    _scanSubscription = null;

    _log.info('Starting BLE discovery stream');
    try {
      final scanStream = _scanner.startScanning(autoStop: false);
      _scanSubscription = _subscribeScanDiscovery(scanStream);
    } on StateError {
      // Another bootstrap path may have started the SDK scan first.
      if (_scanner.stream != null && _scanSubscription == null) {
        _log.info('Attaching to in-flight BLE discovery stream');
        _scanSubscription = _subscribeScanDiscovery(_scanner.stream!);
        return;
      }
      rethrow;
    }
  }

  Future<void> _onSystemDeviceFoundDuringScan(
    BrilliantDevice device,
    String id,
  ) async {
    _log.info(
      'System device found and connected during scan: ${device.device.advName}',
    );

    // User tapped a scanned device — their connect() owns setup; avoid duplicate
    // post-connection work and conflicting UI state.
    if (_isConnecting) {
      _log.info(
        'User connect in progress — skipping parallel system auto-setup',
      );
      return;
    }

    await stopScanning();

    _connectedDevice = device;
    _syncDeviceControllerBleLink(true);

    _connectionSubscription = device.connectionState.listen(
      (event) => _handleConnectionStateChange(event.state, event),
      onError: (error) => _log.severe('Connection monitoring error: $error'),
    );

    ref.read(deviceControllerProvider.notifier).markConnectionSetupPending();
    ref
        .read(bluetoothStatusProvider.notifier)
        .setState(ModalDisplayState.checking);

    _safeUpdateState(
      (s) => s.copyWith(
        connectedDevice: device,
        connectionState: BluetoothConnectionState.checking,
        deviceName: device.device.advName,
        pairedDeviceId: id,
        isScanning: false,
        lastConnectionTime: DateTime.now(),
        userInitiatedDisconnect: false,
      ),
    );
    unawaited(_prefs.clearDeviceDisconnectState(id));

    await _prefs.saveNewPairedDevice(
      deviceId: id,
      deviceName: device.device.advName,
      macAddress: id,
    );

    await _performPostConnectionSetup(device);
  }

  /// iOS may already have the Halo paired/connected (incl. after standby wake).
  /// Runs in parallel with BLE discovery — must not block the scan spinner.
  Future<void> _attemptSystemAutoConnectDuringScan() async {
    if (!ref.mounted || _isGlasslessBleBypass()) {
      return;
    }
    if (_isConnecting || _connectedDevice != null) {
      _log.fine('Skipping system auto-connect — connection already active');
      return;
    }

    try {
      _log.info('Checking for system-connected Halo (parallel with BLE scan)');
      final found =
          await BluetoothDeviceManager.scanForSystemPairedDevices(
            autoConnect: true,
            onDeviceFound: _onSystemDeviceFoundDuringScan,
          ).timeout(
            BluetoothConstants.serviceDiscoveryTimeout +
                const Duration(seconds: 4),
            onTimeout: () {
              _log.info('System device lookup timed out — BLE scan continues');
              return false;
            },
          );
      if (found) {
        _log.info('System auto-connect path completed during scan');
      }
    } catch (e, stackTrace) {
      _log.warning('System auto-connect during scan failed: $e');
      _log.fine('System auto-connect stack: $stackTrace');
    }
  }

  // ── Scan ─────────────────────────────────────────────────────

  @override
  Future<void> startScanning() async {
    unawaited(_startRuntimeIfNeeded());
    try {
      // In-context BT permission gate: request right before scanning. A
      // denial must read as a permission problem with a Settings path —
      // never the misleading "Bluetooth is turned off".
      final btPermissionOk = await PermissionService().ensureBluetoothForScan();
      if (!btPermissionOk) {
        _log.info('Bluetooth permission denied — surfacing Settings CTA');
        const friendlyError =
            BluetoothConstants.bluetoothPermissionDeniedMessage;
        ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
        _safeUpdateState(
          (s) => s.copyWith(errorMessage: friendlyError, isScanning: false),
        );
        return;
      }

      _log.info(
        "Starting device scan. Adapter state: ${FlutterBluePlus.adapterStateNow}",
      );

      // Check if Bluetooth is on
      // If state is unknown, wait for it to resolve (max 2 seconds)
      if (FlutterBluePlus.adapterStateNow == BluetoothAdapterState.unknown) {
        _log.info("Bluetooth state is unknown, waiting for resolution...");
        try {
          await FlutterBluePlus.adapterState
              .where((s) => s != BluetoothAdapterState.unknown)
              .first
              .timeout(const Duration(seconds: 2));
        } catch (e) {
          _log.warning("Timeout waiting for Bluetooth state resolution");
        }
      }

      if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
        _log.info("Bluetooth is NOT on. Attempting enabling execution path.");
        bool tryEnable = false;
        if (Platform.isAndroid) {
          try {
            _log.info("Attempting to turn on Bluetooth...");
            await FlutterBluePlus.turnOn();
            tryEnable = true;
            _log.info(
              "turnOn() awaited. New state: ${FlutterBluePlus.adapterStateNow}",
            );
          } catch (e) {
            _log.warning("Failed to turn on Bluetooth: $e");
          }
        } else {
          _log.info("Not Android, skipping turnOn()");
        }

        // If user just enabled Bluetooth in Settings and returned, allow time for state to propagate
        try {
          await FlutterBluePlus.adapterState
              .where((s) => s == BluetoothAdapterState.on)
              .first
              .timeout(const Duration(seconds: 2));
        } catch (_) {}

        // Re-check state after attempt (or if iOS)
        if (FlutterBluePlus.adapterStateNow != BluetoothAdapterState.on) {
          _log.info("Bluetooth still not on. Setting error state.");
          final friendlyError = tryEnable
              ? "Bluetooth could not be enabled"
              : "Bluetooth is turned off";
          ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);
          _safeUpdateState(
            (s) => s.copyWith(errorMessage: friendlyError, isScanning: false),
          );
          return;
        }
      }

      _log.info(
        "Bluetooth IS on (or enabled). Showing scan UI immediately, then discovery.",
      );

      // Active BLE scan — bring sheet to front and ensure discovery is live.
      if (_scanner.isScanning || _scanSubscription != null) {
        _log.info('Scan already active; ensuring discovery listener');
        _presentScanningUi(clearDiscovered: false);
        await _ensureBleDiscoveryActive();
        return;
      }

      if (_scanBootstrapInProgress) {
        _log.info(
          'Scan bootstrap already running — ensuring discovery is active',
        );
        _presentScanningUi(clearDiscovered: false);
        await _ensureBleDiscoveryActive();
        return;
      }

      _scanBootstrapInProgress = true;
      try {
        _presentScanningUi();

        // Glassless uses the phone mic — never auto-connect a system Halo or
        // leave the modal stuck on "Looking for your Halo…".
        if (_isGlasslessBleBypass()) {
          _log.info(
            'Glassless mode — skipping BLE scan (phone mic session active)',
          );
          _safeUpdateState((s) => s.copyWith(isScanning: false));
          final lkConnected =
              ref.read(liveKitRoomStatusProvider) ==
              RoomConnectionStatus.connected;
          ref
              .read(bluetoothStatusProvider.notifier)
              .setState(
                lkConnected
                    ? ModalDisplayState.connected
                    : ModalDisplayState.disconnected,
              );
          return;
        }

        // Discovery first so the UI never stalls on iOS system-device GATT work
        // (standby wake, already-connected Halo, discoverServices, etc.).
        await _ensureBleDiscoveryActive();

        // Best-effort auto-connect for system-paired Halo — parallel, timed out.
        // Post-connection setup uses the standby-safe binary firmware probe.
        unawaited(_attemptSystemAutoConnectDuringScan());
      } finally {
        _scanBootstrapInProgress = false;
      }
    } catch (error) {
      _log.severe("Failed to start scanning: $error");

      // Convert to user-friendly error message
      final friendlyError = _getUserFriendlyErrorMessage(error);

      // Set modal error state
      ref.read(bluetoothStatusProvider.notifier).setError(friendlyError);

      _safeUpdateState(
        (s) => s.copyWith(errorMessage: friendlyError, isScanning: false),
      );
    }
  }

  @override
  Future<void> stopScanning() async {
    unawaited(_startRuntimeIfNeeded());
    try {
      _log.info("Stopping device scan");

      await _scanSubscription?.cancel();
      _scanSubscription = null;

      await _scanner.stopScanning();

      // Set modal state explicitly based on pairing status
      final newState = state.pairedDeviceId.isNotEmpty
          ? ModalDisplayState.offline
          : ModalDisplayState.disconnected;
      ref.read(bluetoothStatusProvider.notifier).setState(newState);

      _safeUpdateState(
        (s) => s.copyWith(
          isScanning: false,
          connectionState: state.pairedDeviceId.isNotEmpty
              ? BluetoothConnectionState.offline
              : BluetoothConnectionState.disconnected,
        ),
      );
    } catch (error) {
      _log.warning("Error stopping scan: $error");
    }
  }
}
