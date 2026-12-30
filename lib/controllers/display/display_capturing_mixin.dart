part of 'package:noa/controllers/display_controller.dart';

/// Capturing, listening and status hints, XP burst and standby restore.
mixin _DisplayCapturingMixin on _$DisplayController, _DisplayStateMixin {
  /// Untriggered Listening (when in capturing mode but not triggered note-taker or conversing):
  /// No red dot. Rainbow waveform line grayed out to show that it is inactive.
  @override
  Future<void> enterCapturingState({
    bool showListeningHint = true,
    bool capturingDot = false,
  }) async {
    // A live memory capture owns the HUD. Rejoin health, standby wake and
    // app-resume all restore the capturing HUD generically; without this they
    // overwrite "Capturing for memory" with the grey idle chrome, and whatever
    // re-asserts the note HUD flips it back — the display blinks, and two
    // writers racing the same GATT link render partial glyphs.
    if (ref.read(isNoteTakingActiveProvider)) {
      _log.info(
        '[Display] enterCapturingState → note-taking active, keeping '
        'capturing HUD',
      );
      return showNoteTakingCapturing();
    }
    if (ref.read(haloTextHoldProvider)) {
      _log.info(
        '[Display] enterCapturingState skipped — Teleprompter owns Halo',
      );
      return;
    }
    return _enqueueDisplay('enterCapturingState', () async {
      if (_audioTxOwnsGatt()) {
        _log.info('[Display] enterCapturingState skipped — Audio TX owns GATT');
        return;
      }
      resetForNewSession();
      _idleShowListeningHint = false;
      _idleCapturingDot = false;
      _prefersCapturingHint = true;
      _conversingRainbowHold = false;
      _baseLayout = HaloLayout.speechLayout;
      await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
      await _sendSpeechWave(mode: 0);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: '',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
      // Idle moment: fill Lua's avatar slot for the next wake-word card.
      unawaited(_ensureConversingAvatarCached());
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Untriggered Listening: Grayed-out static rainbow waveform line, no red dot, no text.
  Future<void> showUntriggeredListening() async {
    // A live note-taking session owns the HUD. VAS can reach here on a rotation
    // race (hold still held, VAS phase moved) and would otherwise strand the
    // glasses on the grey idle wave while the session keeps capturing.
    if (ref.read(isNoteTakingActiveProvider)) {
      _log.info(
        '[Display] showUntriggeredListening → note-taking active, keeping '
        'capturing HUD',
      );
      return showNoteTakingCapturing();
    }
    return _enqueueDisplay('showUntriggeredListening', () async {
      // Idle again: without this standby treats the HUD as still in use.
      _prefersCapturingHint = true;
      _conversingRainbowHold = false;
      _baseLayout = HaloLayout.speechLayout;
      await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
      await _sendSpeechWave(mode: 0);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: '',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Conversing / Listening: Full-color static rainbow waveform + "Listening" text.
  Future<void> showConversingListening() async {
    return _enqueueDisplay('showConversingListening', () async {
      _speechLayoutPinned = false;
      _conversingRainbowHold = true;
      _baseLayout = HaloLayout.speechLayout;
      if (_imageHeldOverSpeech) {
        _log.fine('[Display] Listening held — Noa picture on the glass');
        return;
      }
      _displayState = _DisplayState.idle;
      await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
      await _sendSpeechWave(mode: 2);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: 'Listening',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Conversing / Thinking: Full-color static rainbow waveform + "Thinking" text.
  Future<void> showConversingThinking() async {
    return _enqueueDisplay('showConversingThinking', () async {
      // Queued behind other display work, this can run after the reply has
      // started; "Thinking" must not overwrite Noa speaking (field 10-07).
      if (ref.read(agentSpeakingProvider)) {
        _log.fine('[Display] Thinking skipped — agent already speaking');
        return;
      }
      _speechLayoutPinned = false;
      _conversingRainbowHold = true;
      _displayState = _DisplayState.idle;
      _baseLayout = HaloLayout.speechLayout;
      await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
      await _sendSpeechWave(mode: 2);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: 'Thinking',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Noa Speaking: Animated rainbow waveform only (no status text).
  Future<void> showNoaSpeaking() async {
    return _enqueueDisplay('showNoaSpeaking', () async {
      _conversingRainbowHold = true;
      _baseLayout = HaloLayout.speechLayout;
      if (_imageHeldOverSpeech) {
        _log.fine('[Display] speaking wave held — Noa picture on the glass');
        return;
      }
      _displayState = _DisplayState.agentSpeaking;
      await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
      await _sendSpeechWave(mode: 1);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: '',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Note Taking / Memory Capturing: No red dot. Show "Capturing for memory"
  /// text fading in and out in Lua, wave hidden.
  Future<void> showNoteTakingCapturing() async {
    return _enqueueDisplay(
      'showNoteTakingCapturing',
      _pushNoteTakingHud,
      priority: DisplayTransactionPriority.displacing,
    );
  }

  Future<void> _pushNoteTakingHud() async {
    _baseLayout = HaloLayout.speechLayout;
    await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
    await _sendSpeechWave(mode: 3);
    await _sendHudChromeImpl(
      const HudChromeRequest(
        text: 'Capturing for memory',
        capturingDot: false,
        kind: HaloDisplayKind.speech,
        persist: true,
      ),
    );
  }

  @override
  Future<void> _pushCapturingListeningHintOrDefer({
    required String reason,
  }) async {
    _log.fine('[Display] $reason: push idle chrome');
    await _restoreIdleChrome();
  }

  void killSpeechWaveForOverlay() {
    _conversingRainbowHold = false;
    _baseLayout = HaloLayout.textLayout;
    _currentLayout = null;
    _commandQueue.enqueueUnawaited('killSpeechWaveForOverlay', () async {
      await _applyTransactionPriority(DisplayTransactionPriority.displacing);
      await _setLayout(HaloLayout.textLayout);
    });
  }

  Future<void> showStatusHint(String text) async {
    await sendPersistentText(text);
  }

  /// "+XP" coin for a finished activity: one packet, Lua draws the gold text
  /// rising from the bottom over the current layout and repaints it after.
  /// No layout or HUD state changes on the phone side. Skipped while an
  /// encounter owns the glass or speech owns GATT. Returns true only when the
  /// packet was handed to the bus, so callers can retry a skipped burst.
  Future<bool> showXpBurst(String text) async {
    final device = _haloDisplayDevice();
    if (device == null) {
      return false;
    }
    if (_encounterCinematicHold > 0) {
      _log.fine('showXpBurst skipped — encounter cinematic hold');
      return false;
    }
    if (_speechLayoutPinned ||
        _displayState == _DisplayState.agentSpeaking ||
        _audioTxOwnsGatt()) {
      _log.fine('showXpBurst skipped — speech owns GATT');
      return false;
    }
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    try {
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.xpBurstFlag,
            Uint8List.fromList(utf8.encode(trimmed)),
          );
      if (!sent) {
        _log.info('[Display] XP coin "$trimmed" not sent — bus skipped it');
        return false;
      }
      _log.info('[Display] XP coin "$trimmed"');
      return true;
    } catch (e) {
      _log.warning('[Display] XP coin send failed: $e');
      return false;
    }
  }

  /// After standby wake: wait for Lua layout, then restore the capturing hint.
  ///
  /// Hard-timeouts BLE work so a background GATT stall cannot block the display
  /// queue for minutes (battery gauge + red-dot chrome-only UI).
  Future<void> restoreCapturingHintAfterStandbyWake() async {
    if (_capturingHintRestoreInFlight) {
      _log.info(
        'restoreCapturingHintAfterStandbyWake: already in flight — skip',
      );
      return;
    }
    if (_speechLayoutPinned ||
        _displayState == _DisplayState.agentSpeaking ||
        _audioTxOwnsGatt()) {
      _log.info(
        'restoreCapturingHintAfterStandbyWake: skip — speech/TTS owns GATT',
      );
      return;
    }
    if (isShowingCapturingIdleHint() &&
        !_capturingHintRasterDeferred &&
        _currentLayout == HaloLayout.textLayout) {
      _log.fine(
        'restoreCapturingHintAfterStandbyWake: idle hint already showing — skip',
      );
      return;
    }
    _capturingHintRestoreInFlight = true;
    try {
      await _enqueueDisplay('restoreCapturingHintAfterStandbyWake', () async {
        final device = ref.read(deviceControllerProvider).device;
        if (device == null) {
          _log.warning(
            'restoreCapturingHintAfterStandbyWake: no device, skipping',
          );
          return;
        }

        _baseLayout = HaloLayout.textLayout;
        _log.info(
          'restoreCapturingHintAfterStandbyWake: waiting for Lua layout settle',
        );

        try {
          await _waitForStandbyLuaLayout().timeout(
            StandbyConfig.luaWakeLayoutTimeout,
          );
        } on TimeoutException {
          _log.warning(
            'restoreCapturingHintAfterStandbyWake: Lua layout wait timed out',
          );
        }

        // A step started by the waking tap (Teleprompter, Live Captions) may
        // have taken Halo while Lua settled; switching layout now would
        // wipe its screen.
        if (ref.read(haloTextHoldProvider)) {
          _log.info(
            'restoreCapturingHintAfterStandbyWake: skip — Teleprompter owns '
            'Halo',
          );
          return;
        }

        _currentLayout = null;
        _currentKind = null;

        // A MiniApp started from standby: its "App running" line went out
        // before Halo woke to an empty screen. Show it again, not the idle
        // hint.
        final programLine = _programStatusLine;
        if (programLine != null &&
            ref.read(simpleExecutionStateNotifierProvider).isRunning) {
          _log.info(
            'restoreCapturingHintAfterStandbyWake: MiniApp running — '
            'showing its status again',
          );
          await _sendPersistentTextImpl(programLine);
          return;
        }

        await _retryStandbyDisplayPush(() async {
          resetForNewSession();
          // The note may be what woke Halo: its HUD went out before Lua was
          // ready, so draw it again instead of the idle chrome.
          if (ref.read(isNoteTakingActiveProvider)) {
            await _pushNoteTakingHud();
            return;
          }
          await _pushCapturingListeningHintOrDefer(
            reason: 'restoreCapturingHintAfterStandbyWake',
          );
        }).timeout(StandbyConfig.displayRestoreTimeout);
        _log.info(
          'restoreCapturingHintAfterStandbyWake: done '
          '(deferredRaster=$_capturingHintRasterDeferred)',
        );
      }, priority: DisplayTransactionPriority.displacing).timeout(
        StandbyConfig.displayRestoreTimeout +
            StandbyConfig.luaWakeLayoutTimeout,
        onTimeout: () {
          _log.warning(
            'restoreCapturingHintAfterStandbyWake: overall timeout — '
            'releasing display queue',
          );
          _currentLayout = null;
        },
      );
    } on TimeoutException {
      _log.warning(
        'restoreCapturingHintAfterStandbyWake: push timed out — '
        'hint may be incomplete',
      );
      _currentLayout = null;
    } finally {
      _capturingHintRestoreInFlight = false;
    }
  }

  /// Non-blocking capturing idle hint (conversing→capturing / rejoin).
  ///
  /// Does **not** wait for Lua standby wake layout — use
  /// [restoreCapturingHintAfterStandbyWake] after device standby.
  @override
  Future<void> restoreCapturingHintNonBlocking({
    String reason = 'capturing',
  }) async {
    if (_speechLayoutPinned || _conversingRainbowHold) {
      _log.fine('restoreCapturingHintNonBlocking($reason): speech hold — skip');
      return;
    }
    // The note HUD is the correct capturing HUD while a capture is open, so
    // there is nothing to restore. Paths that genuinely need to redraw it
    // (standby wake, rejoin) call enterCapturingState, which re-asserts it.
    if (ref.read(isNoteTakingActiveProvider)) {
      _log.fine(
        'restoreCapturingHintNonBlocking($reason): note-taking owns HUD — skip',
      );
      return;
    }
    if (ref.read(haloTextHoldProvider)) {
      _log.fine(
        'restoreCapturingHintNonBlocking($reason): Teleprompter owns Halo — skip',
      );
      return;
    }
    if (_capturingHintRestoreInFlight) {
      _log.fine('restoreCapturingHintNonBlocking($reason): in flight — skip');
      return;
    }
    if (isShowingCapturingIdleHint() && !_capturingHintRasterDeferred) {
      return;
    }
    _log.info('restoreCapturingHintNonBlocking($reason)');
    _capturingHintRestoreInFlight = true;
    unawaited(
      (() async {
        try {
          await enterCapturingState(
            showListeningHint: _idleShowListeningHint,
            capturingDot: _idleCapturingDot,
          ).timeout(StandbyConfig.displayRestoreTimeout);
        } catch (e) {
          _log.warning('restoreCapturingHintNonBlocking($reason): $e');
        } finally {
          _capturingHintRestoreInFlight = false;
        }
      })(),
    );
  }

  Future<void> _waitForStandbyLuaLayout() {
    return ref
        .read(deviceControllerProvider.notifier)
        .waitForLuaWakeLayoutReady(StandbyConfig.luaWakeLayoutTimeout);
  }

  Future<void> _retryStandbyDisplayPush(
    Future<void> Function() pushDisplay,
  ) async {
    Object? lastError;
    for (
      var attempt = 0;
      attempt < StandbyConfig.displayWakeRetryCount;
      attempt++
    ) {
      try {
        await pushDisplay();
        return;
      } catch (e) {
        lastError = e;
        _log.warning(
          'Standby display push failed '
          'attempt ${attempt + 1}/${StandbyConfig.displayWakeRetryCount}: $e',
        );
        if (attempt < StandbyConfig.displayWakeRetryCount - 1) {
          await Future<void>.delayed(StandbyConfig.displayWakeRetryDelay);
        }
      }
    }
    if (lastError != null) {
      _log.warning('Standby display push exhausted retries: $lastError');
    }
  }

  // ===========================================================================
  // Overlay interaction indicators (text only — no BLE ring-color flag in SDK)
  // ===========================================================================

  /// Show "Listening…" on the Halo display.
  ///
  /// Clears any stale image/text sprites first so a prior [sendRasterizedImage]
  /// (camera, display node, encounter art) does not block the listening hint.
  ///
  /// Call when the STT pipeline is active and the user should speak.
  Future<void> sendListeningIndicator() async {
    return _enqueueDisplay('sendListeningIndicator', () async {
      final device = _haloDisplayDevice();
      if (device == null) {
        _log.warning('[Display] sendListeningIndicator: no device');
        return;
      }

      _log.info('[Display] sendListeningIndicator');
      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;

      await _clearEncounterSprites(device);
      await _sendPersistentTextImpl(InteractionConstants.sttListeningPrompt);
    }, priority: DisplayTransactionPriority.displacing);
  }

  Future<void> showProgramRunningStatus(String appName) async {
    return _enqueueDisplay('showProgramRunningStatus', () async {
      final trimmed = appName.trim();
      final line = trimmed.isEmpty
          ? InteractionConstants.miniAppRunningLabel
          : _truncateForHaloText(
              '${InteractionConstants.miniAppRunningLabel}\n$trimmed',
            );
      _log.info('[Display] showProgramRunningStatus: "$line"');
      _programStatusLine = line;
      await _sendPersistentTextImpl(line);
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Same post-overlay restore as PvE — clears sprites and returns to
  /// capturing pulse idle or conversing speech layout.
  Future<void> restoreAfterProgramExit({required bool vasCapturingMode}) =>
      restoreAfterEncounterExit(vasCapturingMode: vasCapturingMode);
}
