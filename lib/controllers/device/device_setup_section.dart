part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerSetupOps on DeviceControllerScriptsOps {
  Future<ProbeResult> _probeLuaVersions(
    BrilliantDevice device, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    try {
      _log.info("Probing device state...");

      final response = await _requestResponseBypassingBus(
        device: device,
        cmdFlag: 0x22,
        payload: const [0x16],
        expectFlag: 0x16,
        timeout: timeout,
      );

      final responseStr = utf8.decode(response);
      _log.info("Device responded to probe: $responseStr");

      final versionInfo = DeviceVersionInfo.fromDeviceResponse(responseStr);

      return ProbeResult(
        responded: true,
        firmwareVersion: versionInfo.firmwareVersion,
        appVersion: versionInfo.appVersion,
        pkgVersion: versionInfo.pkgVersion,
        eui: versionInfo.eui.isEmpty ? null : versionInfo.eui,
      );
    } on TimeoutException {
      _log.info("No response to probe - device in REPL or no Lua running");
      return ProbeResult(responded: false);
    } on BrilliantBluetoothException catch (e) {
      _log.fine("SDK timeout during probe (expected): $e");
      return ProbeResult(responded: false);
    } catch (e) {
      _log.warning("Probe failed with error: $e");
      return ProbeResult(responded: false);
    }
  }

  /// Halo is in the `main.lua` charging hold: Lua runs but stays in
  /// `frame.standby` until a button press. Keep the hold; show Charging and
  /// re-run setup on the button keepalive instead of breaking into the REPL.
  Future<void> _enterChargingIdleAfterProbe(
    BrilliantDevice device,
    HaloChargingProbeObserver observer,
  ) async {
    final battery = observer.lastBattery;
    final charging = battery?.isCharging ?? true;
    _log.info(
      'Halo probe missed but charging-hold frames seen '
      '(heartbeat=${observer.sawHoldHeartbeat}, '
      'battery=${battery?.percent}, charging=$charging) — '
      'Lua running, charging idle; skipping REPL',
    );

    await startLuaMessageListener(device);
    _chargingHoldSetupPending = true;
    _safeUpdateState(
      (s) => s.copyWith(
        isLuaRunning: true,
        scriptStatus: ScriptUploadStatus.completed,
        firmwareStatus: DeviceUpdateStatus.unknown,
        isCharging: charging,
        batteryPercent: battery?.percent ?? s.batteryPercent,
        batteryUpdatedAt: battery?.percent != null
            ? DateTime.now()
            : s.batteryUpdatedAt,
      ),
    );

    // Same path as Lua 'Entering charging standby' (missed before connect).
    scheduleMicrotask(() {
      final chargingSleep = ref.read(haloChargingSleepProvider.notifier);
      unawaited(chargingSleep.onDeviceEnteredChargingSleep());
      if (!charging) {
        // Unplugged but still in the hold — Lua waits for a button press.
        chargingSleep.onChargerChanged(wasCharging: true, isCharging: false);
      }
    });
  }

  Future<void> _setupViaRepl(BrilliantDevice device) async {
    _log.info("PATH A: No response to probe - using REPL approach");

    // Competing string-channel subscribers can race awaitResponse for the
    // firmware print after standby wake — pause monitoring for the REPL query.
    stopLuaMessageListener();

    // Send break signal to ensure we're in REPL (often wakes frame.standby).
    await device.sendBreakSignal();
    await device.drainPrintChannel();
    await _disarmHaloAadViaRepl(device);
    await device.drainPrintChannel(
      quiet: const Duration(milliseconds: 200),
      maxTotal: const Duration(milliseconds: 800),
    );

    // REPL firmware check (retries on stale Lua channel noise / hung writes)
    final firmwareVersion = await _replFirmwareCheck(device);

    final isUpToDate = await DeviceFirmwareVersions.isFirmwareUpToDate(
      device.type,
      firmwareVersion,
    );

    if (!isUpToDate) {
      _log.warning("Firmware outdated, triggering update");
      _log.info("PATH A: Firmware mismatch! Device type: ${device.type}");
      final started = await startHaloFirmwareUpdateIfNeeded(
        device,
        firmwareVersion,
        "PATH A",
        viaRepl: true,
      );
      if (started) {
        return;
      }
      if (device.type != BrilliantDeviceType.halo) {
        await triggerFirmwareUpdate();
      }
      return;
    }

    // Firmware up to date - upload scripts
    _log.info("Firmware up to date, uploading scripts");
    // The check passed; a later upload failure must not relabel it as failed.
    state = state.copyWith(firmwareStatus: DeviceUpdateStatus.upToDate);
    await startLuaMessageListener(device);
    await uploadLuaScripts();
    await resetLuaToRunMain();
    bool started = await _awaitLuaAppStarted();

    if (!started) {
      _log.warning(
        "Lua app did not confirm startup; retrying main script once",
      );
      await resetLuaToRunMain();
      started = await _awaitLuaAppStarted(timeout: const Duration(seconds: 6));
      if (!started) {
        // TODO handle failure to start
        throw Exception("Lua app failed to start after script upload");
      }
    }

    state = state.copyWith(isLuaRunning: true);
  }

  Future<void> _setupWithLuaRunning(
    BrilliantDevice device,
    ProbeResult probeResult,
  ) async {
    _log.info("PATH B: Device responded - Lua app running");
    _log.info(
      "Versions - FW: ${probeResult.firmwareVersion}, "
      "App: ${probeResult.appVersion}, Pkg: ${probeResult.pkgVersion}",
    );

    // Check firmware version against local known version
    final firmwareUpToDate = await DeviceFirmwareVersions.isFirmwareUpToDate(
      device.type,
      probeResult.firmwareVersion!,
    );

    if (!firmwareUpToDate) {
      _log.warning("Firmware needs update");
      final started = await startHaloFirmwareUpdateIfNeeded(
        device,
        probeResult.firmwareVersion ?? '',
        "PATH B",
      );
      if (started) {
        return;
      }
      if (device.type != BrilliantDeviceType.halo) {
        await triggerFirmwareUpdate();
      }
      return;
    }

    // Check script versions
    final localAppVersion = await _scriptManager.getLocalAppVersion();
    final localPkgVersion = await _scriptManager.getLocalPkgVersion();

    final appUpToDate = _scriptHashesMatch(
      probeResult.appVersion,
      localAppVersion,
    );
    final pkgUpToDate = _scriptHashesMatch(
      probeResult.pkgVersion,
      localPkgVersion,
    );

    if (!appUpToDate || !pkgUpToDate) {
      _log.info(
        'Scripts outdated — appUpToDate=$appUpToDate pkgUpToDate=$pkgUpToDate '
        '(device a_v=${probeResult.appVersion} p_v=${probeResult.pkgVersion})',
      );
      // The check passed; a later upload failure must not relabel it as failed.
      state = state.copyWith(firmwareStatus: DeviceUpdateStatus.upToDate);
      if (device.type == BrilliantDeviceType.halo) {
        await _disarmHaloAadViaRepl(device);
      }
      await uploadLuaScripts();
      await resetLuaToRunMain();
      bool started = await _awaitLuaAppStarted();

      if (!started) {
        _log.warning(
          "Lua app did not confirm startup; retrying main script once",
        );
        await resetLuaToRunMain();
        started = await _awaitLuaAppStarted(
          timeout: const Duration(seconds: 6),
        );
        if (!started) {
          // TODO handle failure to start
          throw Exception("Lua app failed to start after script upload");
        }
      }

      state = state.copyWith(isLuaRunning: true);
    } else {
      _log.info("All versions up to date - continuing without breaking Lua");

      // Start listener to receive messages from the already-running app
      await startLuaMessageListener(device);

      state = state.copyWith(
        isLuaRunning: true,
        firmwareStatus: DeviceUpdateStatus.upToDate,
        scriptStatus: ScriptUploadStatus.completed,
      );
    }
  }

  /// Tells the backend which Halo this account connected to.
  /// The EUI comes with the probe when the scripts were current; after an
  /// upload (or the REPL path) the new main.lua is asked once more, through
  /// the bus, never the REPL. A miss is logged; the next connection retries.
  Future<void> _reportHaloConnection(
    BrilliantDevice device,
    ProbeResult probe,
  ) async {
    var eui = probe.eui ?? '';
    var firmware = probe.firmwareVersion ?? state.currentFirmwareVersion;
    if (eui.isEmpty) {
      try {
        final reply = await requestResponse(
          device: device,
          cmdFlag: 0x22,
          payload: const [0x16],
          expectFlag: 0x16,
        );
        final info = DeviceVersionInfo.fromDeviceResponse(
          utf8.decode(reply, allowMalformed: true),
        );
        eui = info.eui;
        if (firmware.isEmpty) {
          firmware = info.firmwareVersion;
        }
      } catch (e) {
        _log.info('[HALO_CONNECTED] EUI read failed: $e');
        return;
      }
    }
    if (eui.isEmpty) {
      _log.info('[HALO_CONNECTED] Halo sent no EUI');
      return;
    }
    await ref
        .read(haloConnectionReporterProvider)
        .report(eui: eui, firmwareVersion: firmware);
  }

  @override
  void cancelPostConnectionSetup({bool preserveScriptUpload = false}) {
    _postConnectionSetupEpoch++;
    _stopHaloOtaBatteryWait();
    _isPerformingPostConnectionSetup = false;

    final wasUploading = state.scriptStatus == ScriptUploadStatus.uploading;
    final hadUploadFailure = state.scriptStatus == ScriptUploadStatus.error;
    final clearingSetup =
        state.scriptStatus == ScriptUploadStatus.checking ||
        state.scriptStatus == ScriptUploadStatus.uploading ||
        state.firmwareStatus == DeviceUpdateStatus.checking;

    if (!clearingSetup) {
      return;
    }

    if (preserveScriptUpload && (wasUploading || hadUploadFailure)) {
      state = state.copyWith(firmwareStatus: DeviceUpdateStatus.unknown);
      return;
    }

    state = state.copyWith(
      scriptStatus: ScriptUploadStatus.idle,
      firmwareStatus: DeviceUpdateStatus.unknown,
    );
  }

  bool _isSetupEpochCurrent(int epoch) => epoch == _postConnectionSetupEpoch;

  bool _shouldAbortSetup(int epoch) {
    if (!_isSetupEpochCurrent(epoch)) {
      return true;
    }
    if (ref.read(glasslessModeNotifierProvider)) {
      return true;
    }
    if (_isBleLinkDown()) {
      return true;
    }
    return false;
  }

  void markConnectionSetupPending() {
    state = state.copyWith(
      isLuaRunning: false,
      scriptStatus: ScriptUploadStatus.checking,
    );
  }

  Future<bool> performPostConnectionSetup(
    BrilliantDevice device, {
    bool Function()? isBleLinkDown,
    Future<void> Function(String deviceId)? onHaloFirmwareUpdateSucceeded,
    void Function(String reason)? onAbandonHaloPostUpdateReconnect,
  }) async {
    if (_isPerformingPostConnectionSetup) {
      _log.fine(
        'Post-connection setup already in progress — skipping duplicate',
      );
      return false;
    }

    _isPerformingPostConnectionSetup = true;
    _chargingHoldSetupPending = false;
    _stopHaloOtaBatteryWait();
    final setupEpoch = _postConnectionSetupEpoch;
    _activeBleLinkDownCheck = isBleLinkDown;
    StreamSubscription<List<int>>? chargingProbeSub;
    _onHaloFirmwareUpdateSucceeded = onHaloFirmwareUpdateSucceeded;
    _onAbandonHaloPostUpdateReconnect = onAbandonHaloPostUpdateReconnect;

    try {
      final priorScriptStatus = state.scriptStatus;
      final forceScriptReupload =
          priorScriptStatus == ScriptUploadStatus.uploading ||
          priorScriptStatus == ScriptUploadStatus.error;
      markConnectionSetupPending();
      state = state.copyWith(
        device: device,
        firmwareStatus: DeviceUpdateStatus.checking,
      );
      _log.info('Performing post-connection setup');

      final haloPostUpdateResume =
          DfuService.isAwaitingHaloPostUpdateReconnect ||
          DfuService.isHaloPostUpdateScriptPhase;
      final probeTimeout = haloPostUpdateResume
          ? const Duration(seconds: 4)
          : const Duration(seconds: 2);

      if (haloPostUpdateResume && device.type == BrilliantDeviceType.halo) {
        await Future.delayed(const Duration(milliseconds: 1200));
        if (_shouldAbortSetup(setupEpoch)) {
          _log.info(
            'Post-connection setup aborted after Halo post-update settle',
          );
          return false;
        }
      }

      // Charging hold ignores the probe but still sends heartbeat keepalive /
      // battery frames on each BLE wake — collect them so PATH A does not
      // break into the REPL while Halo sits on the charger.
      final chargingProbeObserver = HaloChargingProbeObserver();
      if (device.type == BrilliantDeviceType.halo) {
        chargingProbeSub = device.dataResponse.listen(
          chargingProbeObserver.add,
          onError: (Object _) {},
        );
      }

      // Probe before message monitoring — the listener steals firmware probe responses.
      var probeResult = await _probeLuaVersions(device, timeout: probeTimeout);
      if (_shouldAbortSetup(setupEpoch)) {
        _log.info('Post-connection setup aborted after probe');
        return false;
      }

      // Halo in frame.standby() wakes on the first BLE write; Lua needs a moment
      // to finish standby exit before it can answer the version probe.
      if (device.type == BrilliantDeviceType.halo && !probeResult.responded) {
        await Future.delayed(const Duration(milliseconds: 800));
        probeResult = await _probeLuaVersions(device, timeout: probeTimeout);
        if (_shouldAbortSetup(setupEpoch)) {
          _log.info('Post-connection setup aborted after Halo wake probe');
          return false;
        }
      }

      // Stale AAD callbacks flood the BLE string channel and can make the probe
      // miss even when main.lua is running. Disarm first, then retry once.
      if (device.type == BrilliantDeviceType.halo && !probeResult.responded) {
        _log.info(
          'Halo probe missed — clearing stale AAD callback and retrying probe',
        );
        await _disarmHaloAadViaRepl(device);
        probeResult = await _probeLuaVersions(device, timeout: probeTimeout);
        if (_shouldAbortSetup(setupEpoch)) {
          _log.info('Post-connection setup aborted after AAD disarm probe');
          return false;
        }
      }

      await chargingProbeSub?.cancel();
      chargingProbeSub = null;

      if (device.type == BrilliantDeviceType.halo && probeResult.responded) {
        final firmwareVersion = probeResult.firmwareVersion ?? '';
        if (firmwareVersion.isNotEmpty) {
          _safeUpdateState(
            (s) => s.copyWith(currentFirmwareVersion: firmwareVersion),
          );
        }
        final startedUpdate = await startHaloFirmwareUpdateIfNeeded(
          device,
          firmwareVersion,
          'DeviceController.probeFirmwareCheck',
        );
        if (startedUpdate) {
          return false;
        }
        _safeUpdateState(
          (s) => s.copyWith(firmwareStatus: DeviceUpdateStatus.upToDate),
        );
      }

      if (_shouldAbortSetup(setupEpoch)) {
        _log.info('Post-connection setup aborted before device path');
        return false;
      }

      if (!probeResult.responded &&
          device.type == BrilliantDeviceType.halo &&
          chargingProbeObserver.indicatesChargingHold) {
        await _enterChargingIdleAfterProbe(device, chargingProbeObserver);
        return !_shouldAbortSetup(setupEpoch);
      }

      if (!probeResult.responded) {
        // PATH A: Device in REPL / standby — firmware check before Lua listener
        // so awaitResponse is not racing string monitoring after wake.
        await _setupViaRepl(device);
      } else {
        await startLuaMessageListener(device);
        if (_shouldAbortSetup(setupEpoch)) {
          _log.info('Post-connection setup aborted after Lua listener start');
          return false;
        }
        if (forceScriptReupload) {
          await _forceScriptReuploadAfterInterrupt(device);
        } else {
          // PATH B: Device responded - Lua app is running
          await _setupWithLuaRunning(device, probeResult);
        }
      }

      if (_shouldAbortSetup(setupEpoch)) {
        _log.info('Post-connection setup aborted after device path');
        return false;
      }

      // If DFU was initiated during the path handling, skip finalization steps
      if (state.isDFUMode) {
        _log.info('DFU transition in progress; skipping setup finalization');
        return false;
      }

      // Halo firmware update waits on the battery rule — the update screen
      // re-runs setup once the user taps Update.
      if (state.haloOtaWaitingForBattery) {
        _log.info('[OTA] setup paused — waiting for Halo battery');
        return false;
      }

      // Finalize setup
      await setupTapClickHandling(device);

      // Clear post-firmware flag if set
      if (state.isPostFirmwareUpdate == true) {
        state = state.copyWith(isPostFirmwareUpdate: false);
      }

      if (state.firmwareStatus == DeviceUpdateStatus.checking) {
        _safeUpdateState(
          (s) => s.copyWith(firmwareStatus: DeviceUpdateStatus.upToDate),
        );
      }

      _log.info('Post-connection setup complete');
      if (device.type == BrilliantDeviceType.halo) {
        // Never awaited: the connection does not wait on the backend.
        unawaited(_reportHaloConnection(device, probeResult));
      }
      return true;
    } catch (e, stackTrace) {
      if (_isBleLinkDownError(e)) {
        _log.info('Post-connection setup paused — BLE link lost during setup');
        return false;
      }

      _log.severe('Post-connection setup failed: $e');
      _log.fine('Stack trace: $stackTrace');
      _safeUpdateState(
        (s) => s.copyWith(
          // Only the firmware check itself failing marks "Check firmware"
          // failed; a script-upload error after it passed keeps upToDate so
          // the checklist shows one failed step, not two.
          firmwareStatus: s.firmwareStatus == DeviceUpdateStatus.upToDate
              ? DeviceUpdateStatus.upToDate
              : DeviceUpdateStatus.error,
          lastError: e.toString(),
        ),
      );
      rethrow;
    } finally {
      unawaited(chargingProbeSub?.cancel());
      if (_activeBleLinkDownCheck == isBleLinkDown) {
        _activeBleLinkDownCheck = null;
      }
      if (_onHaloFirmwareUpdateSucceeded == onHaloFirmwareUpdateSucceeded) {
        _onHaloFirmwareUpdateSucceeded = null;
      }
      if (_onAbandonHaloPostUpdateReconnect ==
          onAbandonHaloPostUpdateReconnect) {
        _onAbandonHaloPostUpdateReconnect = null;
      }
      if (_isSetupEpochCurrent(setupEpoch)) {
        _isPerformingPostConnectionSetup = false;
      }
    }
  }
}
