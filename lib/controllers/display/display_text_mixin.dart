part of 'package:noa/controllers/display_controller.dart';

/// Status, info and text rendering, layouts and the speech wave.
mixin _DisplayTextMixin on _$DisplayController, _DisplayStateMixin {
  /// "Show my words on Halo": while it is the user's turn in a conversation
  /// (speech screen up, Noa not talking), the status line shows the newest
  /// words instead of "Listening". Never switches layout; the turn's own
  /// "Listening" / blank writes replace it when the turn moves on.
  Future<void> showMyWordsWhileListening(String text) async {
    if (_currentKind != HaloDisplayKind.speech ||
        _displayState == _DisplayState.agentSpeaking ||
        _speechLayoutPinned ||
        _audioTxOwnsGatt()) {
      return;
    }
    final words = _wordsTail(
      TeleprompterScript.asciiFold(text).replaceAll(RegExp(r'\s+'), ' '),
      _myWordsMaxChars,
    );
    if (words.isEmpty) {
      return;
    }
    // Whisper often repeats the same text; it is already on the glass.
    if (words == _lastHudText && _lastHudLayoutWrites == _layoutWrites) {
      return;
    }
    await _sendHudChromeImpl(
      HudChromeRequest(
        text: words,
        capturingDot: false,
        kind: HaloDisplayKind.speech,
        persist: false,
      ),
      deferOnSkip: false,
    );
  }

  static const int _myWordsMaxChars = 60;

  /// The last [max] characters of [text], starting at a word.
  static String _wordsTail(String text, int max) {
    final trimmed = text.trim();
    if (trimmed.length <= max) {
      return trimmed;
    }
    final cut = trimmed.substring(trimmed.length - max);
    final space = cut.indexOf(' ');
    return space < 0 ? cut : cut.substring(space + 1);
  }

  Future<void> showStatus(
    BrilliantDevice device, {
    required String text,
    String emoji = '',
    int x = 1,
    int y = 1,
  }) async {
    return _enqueueDisplay('showStatus', () async {
      _lastStatusText = text;
      _lastStatusEmoji = emoji;
      // Respect a short lock when info text just drew, to avoid stomping.
      final now = DateTime.now();
      final lockUntil = _statusLockUntil;
      if (lockUntil != null && now.isBefore(lockUntil)) {
        final delay = lockUntil.difference(now);
        await Future.delayed(delay);
      }

      try {
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.messageResponseFlag,
              TxRichText(
                text: text,
                x: x,
                y: y,
                paletteOffset: 1,
                spacing: 4,
                emoji: emoji,
              ).pack(),
            );
        _log.info('Display status sent successfully');
      } catch (e, stack) {
        _log.warning('Display status failed: $e', e, stack);
        rethrow;
      }
    }, priority: DisplayTransactionPriority.displacing);
  }

  Future<void> showInfo(
    BrilliantDevice device, {
    required String text,
    int x = 1,
    int y = 24,
    String? emoji,
    int? paletteOffset,
    int? spacing,
    int durationMs = 0, // if > 0, enqueue instead of immediate
  }) async {
    if (durationMs > 0) {
      await enqueueInfoBatch(device, [
        (
          text: text,
          x: x,
          y: y,
          emoji: emoji,
          paletteOffset: paletteOffset,
          spacing: spacing,
        ),
      ], durationMs: durationMs);
      return;
    }
    return _enqueueDisplay('showInfo', () async {
      try {
        // Send status if it exists
        if (_lastStatusText != null) {
          await ref
              .read(haloDeviceBusProvider.notifier)
              .send(
                device,
                DeviceProtocolFlags.messageResponseFlag,
                TxRichText(
                  text: _lastStatusText!,
                  x: 1,
                  y: 1,
                  paletteOffset: 1,
                  spacing: 4,
                  emoji: _lastStatusEmoji ?? '',
                ).pack(),
              );
        }

        // Send info
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.messageResponseFlag,
              TxRichText(
                text: text,
                x: x,
                y: y,
                paletteOffset: paletteOffset ?? 1,
                spacing: spacing ?? 4,
                emoji: emoji ?? '',
              ).pack(),
            );

        _statusLockUntil = DateTime.now().add(
          const Duration(milliseconds: 1200),
        );
        _log.info('Display info sent successfully');
      } catch (e, stack) {
        _log.warning('Display info failed: $e', e, stack);
        rethrow;
      }
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Render multiple text lines in one go (near-simultaneous on device).
  /// Each entry is a tuple: (text, x, y, emoji?, paletteOffset?, spacing?).
  Future<void> renderTexts(
    BrilliantDevice device,
    List<
      ({
        String text,
        int x,
        int y,
        String? emoji,
        int? paletteOffset,
        int? spacing,
      })
    >
    lines,
  ) async {
    return _enqueueDisplay(
      'renderTexts',
      () => _renderTextsImpl(device, lines),
      priority: DisplayTransactionPriority.displacing,
    );
  }

  Future<void> _renderTextsImpl(
    BrilliantDevice device,
    List<
      ({
        String text,
        int x,
        int y,
        String? emoji,
        int? paletteOffset,
        int? spacing,
      })
    >
    lines,
  ) async {
    try {
      // Send each line as a separate message
      for (final line in lines) {
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.messageResponseFlag,
              TxRichText(
                text: line.text,
                x: line.x,
                y: line.y,
                paletteOffset: line.paletteOffset ?? 1,
                spacing: line.spacing ?? 4,
                emoji: line.emoji ?? '',
              ).pack(),
            );
      }

      _log.info('Display rendered ${lines.length} text lines successfully');
    } catch (e, stack) {
      _log.warning('Display renderTexts failed: $e', e, stack);
      rethrow;
    }

    final hadInfo = lines.any((l) => l.y > 1);
    if (hadInfo) {
      _statusLockUntil = DateTime.now().add(const Duration(milliseconds: 1200));
    }
  }

  /// Enqueue a batch of info lines on the main display command queue.
  Future<void> enqueueInfoBatch(
    BrilliantDevice device,
    List<
      ({
        String text,
        int x,
        int y,
        String? emoji,
        int? paletteOffset,
        int? spacing,
      })
    >
    lines, {
    int durationMs = 1500,
  }) async {
    return _enqueueDisplay('infoBatch', () async {
      await _renderTextsImpl(device, lines);
      final duration = Duration(milliseconds: durationMs);
      _statusLockUntil = DateTime.now().add(duration);
      await Future.delayed(duration);
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Public entry — dev tools and recovery flows.
  Future<void> recoverFromFailedImage() async {
    return _enqueueDisplay('recoverFromFailedImage', () async {
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }
      await _recoverImagePipeline(
        device: device,
        bus: ref.read(haloDeviceBusProvider.notifier),
      );
    }, priority: DisplayTransactionPriority.urgent);
  }

  /// [overSpeech] lets a Noa picture's layout through the speech pin and
  /// Audio TX as a control write.
  @override
  Future<void> _setLayout(
    HaloLayout layout, {
    bool allowDuringSpeechPin = false,
    bool overSpeech = false,
  }) async {
    _conversingCardGen++;
    final device = _haloDisplayDevice();
    if (device == null) {
      return;
    }
    // Speech pin: block textLayout / other flaps that contend with LC3 Audio TX
    // on the shared BLE link (GATT busy → pacer underruns → word skips).
    // [allowDuringSpeechPin] lets the intentional text→speech arming sequence
    // through after we pin early at speakStream start.
    if (_speechLayoutPinned &&
        layout != HaloLayout.speechLayout &&
        !allowDuringSpeechPin &&
        !overSpeech) {
      _log.fine('Set layout suppressed (speech pinned): ${layout.name}');
      return;
    }
    final speechChrome = layout == HaloLayout.speechLayout || overSpeech;
    if (_audioTxOwnsGatt() && !speechChrome) {
      _log.info('Set layout suppressed (Audio TX): ${layout.name}');
      return;
    }
    if (_currentLayout == layout) {
      return; // cache hit
    }

    try {
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.setLayoutFlag,
            TxCode(value: layout.value).pack(),
            trafficClass: speechChrome ? BleTrafficClass.control : null,
          );
      if (!sent) {
        // Skipped by the bus (Audio TX edge): leave the cache unset so the
        // glass and our record never disagree, and re-apply after release.
        _log.info('Set layout skipped by bus: ${layout.name} — replay due');
        _layoutReplayDue = true;
        _scheduleReplayAfterTxRelease('layout ${layout.name}');
        return;
      }
      _currentLayout = layout;
      _layoutWrites++;
      _log.info("Set layout to ${layout.name}");
    } catch (e) {
      _log.warning("Failed to set layout: $e");
    }
  }

  Future<void> sendRasterizedText(
    String text, {
    int width = 182,
    int lineHeight = 21,
    int fontSize = 16,
    int maxDisplayLines = 4,
    String fontFamily = AppFonts.pixel,
  }) async {
    // Layout pinned during agent speech: defer (keep only the latest text)
    // so transcript pushes don't flap the layout / contend with LC3 TX.
    final hud = _isCapturingHintText(text)
        ? HaloIdleChrome.capturing(
            showListeningHint: true,
            capturingDot: _idleCapturingDot,
          )
        : HaloIdleChrome.status(text);
    if (_speechLayoutPinned) {
      _log.fine('sendRasterizedText: deferred during speech — "$text"');
      _deferredHud = hud;
      return;
    }
    final gen = _hudCoalesce.submit(hud);
    return _enqueueDisplay('sendRasterizedText', () async {
      final latest = _hudCoalesce.takeIfCurrent(gen);
      if (latest == null) {
        return;
      }
      await _sendHudChromeImpl(latest);
    }, priority: DisplayTransactionPriority.displacing);
  }

  @override
  Future<void> sendPersistentText(String text) async {
    if (text.trim().isEmpty) {
      _log.warning('sendPersistentText: empty text, skipping');
      return;
    }
    return _enqueueDisplay(
      'sendPersistentText',
      () => _sendPersistentTextImpl(text),
      priority: DisplayTransactionPriority.displacing,
    );
  }

  @override
  Future<void> _sendPersistentTextImpl(String text) async {
    await _sendHudChromeImpl(
      _isCapturingHintText(text)
          ? HaloIdleChrome.capturing(
              showListeningHint: true,
              capturingDot: _idleCapturingDot,
            )
          : HaloIdleChrome.status(text, persist: true),
    );
  }

  Future<void> startSpeechWave({bool forceArm = false}) async {
    return _enqueueDisplay('startSpeechWave', () async {
      if (_encounterCinematicHold > 0) {
        _log.fine(
          'startSpeechWave suppressed — encounter cinematic hold active',
        );
        return;
      }
      _conversingRainbowHold = true;
      _baseLayout = HaloLayout.speechLayout;
      _notifyCapturingDisplayActivity();
      if (_imageHeldOverSpeech) {
        _log.fine('[Display] speech wave held — Noa picture on the glass');
        return;
      }
      _displayState = _DisplayState.agentSpeaking;
      await _applyVisualState();
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Send speech layout + wave before LC3 Audio TX starts.
  ///
  /// Arms once per speech run: while the pin is held, re-arms are no-ops so
  /// the layout is not re-sent mid-utterance (BLE contention with LC3 TX).
  Future<void> armSpeechPresentationBeforeTx() async {
    final inFlight = _armSpeechInFlight;
    if (inFlight != null) {
      await inFlight;
      return;
    }
    final done = Completer<void>();
    _armSpeechInFlight = done.future;
    try {
      await _armSpeechPresentationBeforeTxBody();
    } finally {
      if (!done.isCompleted) {
        done.complete();
      }
      if (identical(_armSpeechInFlight, done.future)) {
        _armSpeechInFlight = null;
      }
    }
  }

  Future<void> _armSpeechPresentationBeforeTxBody() async {
    if (_encounterCinematicHold > 0) {
      return;
    }
    if (_speechLayoutPinned) {
      _log.fine('armSpeechPresentationBeforeTx: already pinned — skip');
      return;
    }
    // Pin immediately so concurrent transcript UI cannot flap textLayout
    // over BLE while we settle the intentional text→speech sequence
    // (allowed via allowDuringSpeechPin).
    _speechLayoutPinned = true;
    try {
      if (UserPrefs().haloTtsDisplayOff) {
        // A/B: OLED off during TTS (~marginal loudness). Skip speech wave.
        _ttsDisplayPowerSaveActive = true;
        _displayState = _DisplayState.agentSpeaking;
        _notifyCapturingDisplayActivity();
        await _setDisplayPowerSave(on: true);
        return;
      }
      _ttsDisplayPowerSaveActive = false;
      await activateSpeechLayout();
      await startSpeechWave(forceArm: true);
    } catch (e) {
      _log.warning('armSpeechPresentationBeforeTx failed: $e');
    }
  }

  /// [conversationEnding]: the user said goodbye, so go straight to the idle
  /// look (grey wave, no text) instead of "Listening" for a follow-up.
  Future<void> stopSpeechWave({bool conversationEnding = false}) async {
    return _enqueueDisplay('stopSpeechWave', () async {
      if (_encounterCinematicHold > 0) {
        return;
      }
      if (conversationEnding) {
        _conversingRainbowHold = false;
      }
      // A memory capture keeps its own HUD (as in enterCapturingState). The
      // wave-off is delayed, so a note opened right after a reply is already
      // on the glass here: release the speech state, draw nothing.
      if (ref.read(isNoteTakingActiveProvider)) {
        _conversingRainbowHold = false;
        _speechLayoutPinned = false;
        if (_displayState == _DisplayState.agentSpeaking) {
          _displayState = _DisplayState.idle;
        }
        if (_ttsDisplayPowerSaveActive) {
          _ttsDisplayPowerSaveActive = false;
          await _setDisplayPowerSave(on: false);
        }
        return;
      }
      if (_imageHeldOverSpeech) {
        // The picture's owner releases it and restores the HUD then.
        _speechLayoutPinned = false;
        if (_ttsDisplayPowerSaveActive) {
          _ttsDisplayPowerSaveActive = false;
          await _setDisplayPowerSave(on: false);
        }
        return;
      }
      if (_audioTxOwnsGatt()) {
        _log.fine(
          'stopSpeechWave: Audio TX live — freeze wave only (control 0x70)',
        );
        _speechLayoutPinned = false;
        final mode = _conversingRainbowHold ? 2 : 0;
        await _sendSpeechWave(mode: mode);
        if (_conversingRainbowHold) {
          _displayState = _DisplayState.idle;
          await _sendHudChromeImpl(
            const HudChromeRequest(
              text: 'Listening',
              capturingDot: false,
              kind: HaloDisplayKind.speech,
              persist: true,
            ),
          );
        } else if (conversationEnding) {
          _displayState = _DisplayState.idle;
          await _sendHudChromeImpl(
            const HudChromeRequest(
              text: '',
              capturingDot: false,
              kind: HaloDisplayKind.speech,
              persist: true,
            ),
          );
        }
        return;
      }
      _speechLayoutPinned = false;
      if (_ttsDisplayPowerSaveActive) {
        _ttsDisplayPowerSaveActive = false;
        await _setDisplayPowerSave(on: false);
      }
      if (_conversingRainbowHold) {
        _displayState = _DisplayState.idle;
        _deferredHud = null;
        await _sendSpeechWave(mode: 2);
        await _sendHudChromeImpl(
          const HudChromeRequest(
            text: 'Listening',
            capturingDot: false,
            kind: HaloDisplayKind.speech,
            persist: true,
          ),
        );
        return;
      }
      _displayState = _DisplayState.idle;
      await _sendSpeechWave(mode: 0);
      await _sendHudChromeImpl(
        const HudChromeRequest(
          text: '',
          capturingDot: false,
          kind: HaloDisplayKind.speech,
          persist: true,
        ),
      );
      _flushDeferredHud();
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Halo OLED power_save via protocol 0x72 (Lua [DISPLAY_POWER_SAVE_MSG]).
  Future<void> _setDisplayPowerSave({required bool on}) async {
    final device = _haloDisplayDevice();
    if (device == null) {
      return;
    }
    try {
      await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.displayPowerSaveFlag,
            TxCode(value: on ? 1 : 0).pack(),
          );
      _log.info('[Display] power_save=${on ? "ON" : "OFF"} (TTS A/B)');
    } catch (e) {
      _log.warning('[Display] power_save send failed: $e');
    }
  }

  /// Replays the last HUD chrome deferred during pinned speech or audio TX.
  @override
  void flushDeferredHud() {
    final deferred = _deferredHud;
    if (deferred == null) {
      return;
    }
    _deferredHud = null;
    _deferredHudAt = null;
    _commandQueue.enqueueUnawaited(
      'deferredHud',
      () => _sendHudChromeImpl(deferred),
    );
  }

  void _flushDeferredHud() => flushDeferredHud();
}
