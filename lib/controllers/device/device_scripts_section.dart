part of 'package:noa/controllers/device_controller.dart';

mixin DeviceControllerScriptsOps on DeviceControllerFirmwareOps {
  Future<void> checkScriptVersion(BrilliantDevice device) async {
    _log.info("Checking script version");
    _safeUpdateState(
      (s) => s.copyWith(
        scriptStatus: ScriptUploadStatus.checking,
        lastError: null,
      ),
    );

    try {
      // Use simplified requestResponse with retry
      final payload = await BluetoothRetryHelper.withRetry(
        operation: () => requestResponse(
          device: device,
          cmdFlag: 0x22,
          payload: const [0x17],
          expectFlag: 0x17,
          timeout: const Duration(milliseconds: 800),
        ),
        device: device,
        operationName: 'script version check',
      );

      // Parse A_hash|P_hash format
      final versionString = utf8.decode(payload).trim();
      final re = RegExp(r'^A_([0-9a-fA-F]{8,32})\|P_([0-9a-fA-F]{8,32})$');
      final match = re.firstMatch(versionString);

      if (match != null) {
        final deviceAppHash = match.group(1)!;
        final devicePkgHash = match.group(2)!;

        _log.info(
          "Device script versions - App: $deviceAppHash, Pkg: $devicePkgHash",
        );

        // Get local versions from ScriptManager
        final localAppHash = await _scriptManager.getLocalAppVersion();
        final localPkgHash = await _scriptManager.getLocalPkgVersion();

        // Compare (case-insensitive).
        // If localAppHash is null (app_version.lua missing from assets),
        // skip the app-hash comparison — only rely on pkg-hash.
        // A missing asset means a build packaging gap, not a device mismatch.
        final appHashMatches =
            localAppHash == null ||
            deviceAppHash.toLowerCase() == localAppHash.toLowerCase();
        final pkgHashMatches =
            localPkgHash == null ||
            devicePkgHash.toLowerCase() == localPkgHash.toLowerCase();
        final needsUpdate = !appHashMatches || !pkgHashMatches;

        _safeUpdateState(
          (s) => s.copyWith(
            scriptStatus: needsUpdate
                ? ScriptUploadStatus.uploading
                : ScriptUploadStatus.completed,
            lastError: null,
          ),
        );

        _log.info(
          "Script status: ${needsUpdate ? 'needs update' : 'up-to-date'} "
          "(appHash=${appHashMatches ? 'ok' : 'mismatch'}, "
          "pkgHash=${pkgHashMatches ? 'ok' : 'mismatch'})",
        );
      } else {
        _log.warning("Invalid script version format: $versionString");
        _safeUpdateState(
          (s) => s.copyWith(
            scriptStatus: ScriptUploadStatus.uploading,
            lastError: null,
          ),
        );
      }
    } on TimeoutException {
      _log.warning("Script check timeout - assuming scripts needed");
      _safeUpdateState(
        (s) => s.copyWith(
          scriptStatus: ScriptUploadStatus.uploading,
          lastError: "Script check timeout",
        ),
      );
    } catch (e) {
      _log.severe("Script check failed: $e");
      _safeUpdateState(
        (s) => s.copyWith(
          scriptStatus: ScriptUploadStatus.error,
          lastError: e.toString(),
        ),
      );
    }
  }

  Future<void> uploadLuaScripts() async {
    if (state.device == null) {
      _log.warning("Cannot upload scripts - no device connected");
      return;
    }

    _log.info("Uploading Lua scripts");
    state = state.copyWith(scriptStatus: ScriptUploadStatus.uploading);

    // Kick off modal upload progress
    try {
      ref
          .read(bluetoothControllerProvider.notifier)
          .updateUploadProgress(0.001);
    } catch (_) {}

    try {
      // A break that lands inside a Lua pcall is swallowed and main.lua keeps
      // running; REPL lines sent after it fill the firmware's 1 KB REPL ring
      // until a write fails with "apple-code: 17". Confirm the REPL answers
      // before sending anything, and if the ring still filled, break again
      // (which clears it) and retry the prep once.
      await _breakUntilReplResponds(state.device!);
      try {
        await _prepareReplAndWipeFiles(state.device!);
      } catch (e) {
        if (!_isReplBufferFullError(e)) {
          rethrow;
        }
        _log.warning(
          'REPL buffer full before upload ($e) — breaking again, retrying once',
        );
        await _breakUntilReplResponds(state.device!);
        await _prepareReplAndWipeFiles(state.device!);
      }

      // Load scripts from ScriptManager
      final scripts = await _scriptManager.loadLuaScripts();
      _log.info("Loaded ${scripts.length} scripts to upload");

      // Upload each script with retry logic
      for (int i = 0; i < scripts.length; i++) {
        if (_isBleLinkDown()) {
          throw const BrilliantBluetoothException('Device is disconnected');
        }

        final script = scripts[i];
        bool uploadSuccess = false;
        Exception? lastError;

        // Update current script name in state
        state = state.copyWith(currentUploadingScript: script.filename);

        // Retry up to 3 times per script
        for (int attempt = 1; attempt <= 3 && !uploadSuccess; attempt++) {
          try {
            _log.fine("Uploading ${script.filename} (attempt $attempt/3)");
            await BrilliantScriptUpload.upload(
              state.device!,
              script.filename,
              script.content,
            );
            uploadSuccess = true;
            _log.fine("Successfully uploaded ${script.filename}");
          } catch (e) {
            lastError = e is Exception ? e : Exception(e.toString());
            _log.warning(
              "Upload attempt $attempt failed for ${script.filename}: $e",
            );

            if (attempt < 3) {
              // Exponential backoff: 200ms, 400ms, 800ms
              final delayMs = 200 * (1 << (attempt - 1));
              await Future.delayed(Duration(milliseconds: delayMs));
            }
          }
        }

        if (!uploadSuccess) {
          throw lastError ?? Exception("Upload failed for ${script.filename}");
        }

        // Update progress
        final progress = (i + 1) / scripts.length;
        state = state.copyWith(scriptProgress: progress);
        _log.fine("Upload progress: ${(progress * 100).toInt()}%");
        try {
          ref
              .read(bluetoothControllerProvider.notifier)
              .updateUploadProgress(progress);
        } catch (_) {}
      }

      state = state.copyWith(
        scriptStatus: ScriptUploadStatus.completed,
        isLuaRunning: false,
      );
      _log.info("Script upload completed successfully");
    } catch (e) {
      _log.severe("Script upload failed: $e");
      state = state.copyWith(
        scriptStatus: ScriptUploadStatus.error,
        lastError: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> stopLuaApp(BrilliantDevice device) async {
    await _stopLuaApp();
  }

  Future<void> _stopLuaApp() async {
    if (state.device == null) return;

    try {
      await state.device!.sendBreakSignal();
      _safeUpdateState((s) => s.copyWith(isLuaRunning: false));
    } catch (e) {
      _log.warning("Error sending break signal: $e");
    }
  }

  /// Break until the REPL answers. main.lua swallows a break that arrives
  /// inside a pcall (log 2026-10-07 17:58: "power_save error: interrupted"
  /// then "Wake layout ready"), so one break is not proof the script stopped.
  Future<void> _breakUntilReplResponds(BrilliantDevice device) async {
    const maxBreaks = 3;
    for (int attempt = 1; attempt <= maxBreaks; attempt++) {
      // Break has its own 200 ms settle; drain soaks the "interrupted" banner
      // so it cannot be mistaken for the probe reply.
      await device.sendBreakSignal();
      await device.drainPrintChannel();
      bool responsive;
      try {
        responsive = await _isReplResponsiveIgnoringBinary(device);
      } catch (e) {
        // The probe line itself is refused while the ring is still full
        // (break bypasses the ring, the next break clears it): not live yet.
        if (!_isReplBufferFullError(e)) {
          rethrow;
        }
        responsive = false;
      }
      if (responsive) {
        if (attempt > 1) {
          _log.info('REPL responsive after $attempt breaks');
        }
        return;
      }
      _log.warning(
        'REPL not responsive after break $attempt/$maxBreaks — Lua still running',
      );
    }
    throw const BrilliantBluetoothException(
      'Lua app did not stop after 3 break signals',
    );
  }

  /// REPL prep before the file writes: AAD disarm, Halo splash, remove_all.
  Future<void> _prepareReplAndWipeFiles(BrilliantDevice device) async {
    await _disarmHaloAadViaRepl(device);
    if (device.type == BrilliantDeviceType.halo) {
      _log.info("Showing splash screen before script upload");
      await DeviceControllerCore._showSplashScreen(device);
      await BrilliantScriptUpload.clearDeviceFiles(device);
    }
  }

  /// Firmware refuses a REPL write with ATT 0x11 when its REPL ring is full;
  /// iOS reports it as "apple-code: 17 | Resources are insufficient".
  bool _isReplBufferFullError(Object error) {
    final message = error.toString().toLowerCase();
    return message.contains('apple-code: 17') ||
        message.contains('insufficient');
  }

  Future<void> resetLuaToRunMain() async {
    try {
      _log.info("Activating main script with require('main')");

      if (state.device == null) {
        throw Exception("No connected device for starting main script");
      }

      // await state.device!.sendString(
      //   "require('main')",
      //   awaitResponse: true,
      //   log: true,
      // );
      await state.device!.sendResetSignal();

      _log.info("Main script startup initiated");
    } catch (e) {
      _log.warning("Error starting main script: $e");
      state = state.copyWith(lastError: e.toString());
      rethrow;
    }
  }

  Future<void> _forceScriptReuploadAfterInterrupt(
    BrilliantDevice device,
  ) async {
    _log.info(
      'Forced script re-upload — prior session interrupted script transfer',
    );
    if (device.type == BrilliantDeviceType.halo) {
      await _disarmHaloAadViaRepl(device);
    }
    await uploadLuaScripts();
    await resetLuaToRunMain();
    var started = await _awaitLuaAppStarted();

    if (!started) {
      _log.warning(
        'Lua app did not confirm startup after forced re-upload; retrying once',
      );
      await resetLuaToRunMain();
      started = await _awaitLuaAppStarted(timeout: const Duration(seconds: 6));
      if (!started) {
        throw Exception(
          'Lua app failed to start after forced script re-upload',
        );
      }
    }

    state = state.copyWith(isLuaRunning: true);
  }

  Future<void> startLuaMessageListener(BrilliantDevice device) async {
    if (state.isLuaMessageListenerActive) {
      _log.info("🔄 Lua message listener already active, skipping");
      return;
    }

    _log.info(
      "🎯 Starting Lua message listener for device: ${device.device.advName}",
    );

    // Initialize stream controller if needed
    if (_luaMessageController == null || _luaMessageController!.isClosed) {
      _log.info("📡 Creating new Lua message stream controller");
      _luaMessageController = StreamController<String>.broadcast();
      _luaMessageStream = _luaMessageController!.stream;
    }

    _safeUpdateState(
      (current) => current.copyWith(isLuaMessageListenerActive: true),
    );

    // Start comprehensive message monitoring which will handle Lua messages
    _log.info("Starting comprehensive message monitoring...");
    _startMessageMonitoring(device);
    _log.info("Lua message listener setup completed");
  }

  void stopLuaMessageListener() {
    if (!state.isLuaMessageListenerActive) return;

    _log.info("Stopping Lua message listener");
    _safeUpdateState(
      (current) => current.copyWith(isLuaMessageListenerActive: false),
    );
    _stopMessageMonitoring();
  }

  Map<String, dynamic> getLuaMessageStats() {
    return {
      'totalMessages': state.luaMessageCount,
      'lastMessage': state.lastLuaMessage,
      'listenerActive': state.isLuaMessageListenerActive,
      'lastMessageTime': _lastMessageTime?.toIso8601String(),
    };
  }
}
