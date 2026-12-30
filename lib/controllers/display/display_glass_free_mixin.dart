part of 'package:noa/controllers/display_controller.dart';

/// HUD chrome, show-when-glass-free requests and the replay after a TX release.
mixin _DisplayGlassFreeMixin on _$DisplayController, _DisplayStateMixin {
  /// Returns true when the HUD write went out. With [deferOnSkip] false a
  /// skipped write is not parked for replay — the caller owns the retry
  /// ([showWhenGlassFree]).
  @override
  Future<bool> _sendHudChromeImpl(
    HudChromeRequest req, {
    bool deferOnSkip = true,
  }) async {
    _conversingCardGen++;
    final device = _haloDisplayDevice();
    if (device == null) {
      return false;
    }
    // Speech chrome (Thinking / Listening text) uses
    // BleTrafficClass.control and does not contend with LC3 Audio TX.
    // Only defer non-speech HUD (text/status) during active TX.
    if (_audioTxOwnsGatt() && req.kind != HaloDisplayKind.speech) {
      if (deferOnSkip) {
        _deferHud(req, reason: 'Audio TX');
      }
      _log.fine(
        '[Display] HUD deferred (Audio TX) '
        'kind=${req.kind.name} text="${req.text}"',
      );
      return false;
    }
    if ((_speechLayoutPinned || _conversingRainbowHold) &&
        req.kind != HaloDisplayKind.speech) {
      if (deferOnSkip) {
        _deferHud(req, reason: 'speech pin');
      }
      _log.fine(
        '[Display] HUD deferred (speech pin/conversing rainbow) '
        'kind=${req.kind.name} text="${req.text}"',
      );
      return false;
    }

    if (req.kind.isTextLayout) {
      _textRevertGeneration++;
      _revertTimer?.cancel();
      _displayState = _DisplayState.textLocked;
      if (req.kind == HaloDisplayKind.statusText &&
          !_isCapturingHintText(req.text)) {
        _notifyCapturingDisplayActivity();
      }
      if (req.kind == HaloDisplayKind.idleChrome) {
        _prefersCapturingHint = req.capturingDot;
        _capturingHintRasterDeferred = false;
      } else if (req.kind == HaloDisplayKind.statusText &&
          req.persist &&
          !_isCapturingHintText(req.text)) {
        _prefersCapturingHint = false;
      }
    }

    await _ensureKind(req.kind);
    // Speech chrome (Thinking / Listening text during conversing) uses
    // BleTrafficClass.control so it passes through the device bus even
    // while TTS owns GATT — matching _sendSpeechWave and _setLayout.
    final isSpeechChrome = req.kind == HaloDisplayKind.speech;
    try {
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.lightStatusFlag,
            TxHudChrome.pack(capturingDot: req.capturingDot, text: req.text),
            trafficClass: isSpeechChrome ? BleTrafficClass.control : null,
          );
      if (!sent) {
        // Skipped by the bus, not shown: park it for the TX-release replay.
        if (deferOnSkip) {
          _deferHud(req, reason: 'bus skip');
        }
        _log.info(
          '[Display] HUD skipped by bus — '
          '${deferOnSkip ? 'replay due' : 'caller retries'} '
          'kind=${req.kind.name} text="${req.text}"',
        );
        return false;
      }
      _lastHudText = req.text;
      _lastHudLayoutWrites = _layoutWrites;
      _log.info(
        '[Display] HUD chrome kind=${req.kind.name} '
        'dot=${req.capturingDot} text="${req.text}"',
      );
    } catch (e) {
      _log.warning('[Display] HUD chrome send failed: $e');
      return false;
    }

    if (req.kind == HaloDisplayKind.idleChrome) {
      _displayState = _DisplayState.idle;
    } else if (req.kind == HaloDisplayKind.statusText) {
      if (req.text.isEmpty || _isCapturingHintText(req.text)) {
        _displayState = _DisplayState.idle;
      } else if (req.persist) {
        _displayState = _DisplayState.textLocked;
      } else {
        final revertGen = _textRevertGeneration;
        _revertTimer = Timer(DisplayLayoutDelays.textLockRevert, () {
          if (_textRevertGeneration == revertGen) {
            _displayState = _DisplayState.idle;
            _commandQueue.enqueueUnawaited(
              'textLockRevert',
              _restoreIdleChrome,
            );
          }
        });
      }
    }
    return true;
  }

  void _deferHud(HudChromeRequest req, {required String reason}) {
    _deferredHud = req;
    _deferredHudAt = DateTime.now();
    _scheduleReplayAfterTxRelease('hud ($reason)');
  }

  /// Keeps only the newest skipped image; replayed after Audio TX releases.
  @override
  void _deferImageUntilTxRelease(String label, Future<void> Function() replay) {
    _pendingImageReplay = replay;
    _pendingImageReplayAt = DateTime.now();
    _pendingImageReplayLabel = label;
    _log.info('[Display] $label deferred until Audio TX releases');
    _scheduleReplayAfterTxRelease(label);
  }

  @override
  void _dropPendingImageReplay(String reason) {
    if (_pendingImageReplay == null) {
      return;
    }
    _log.fine(
      '[Display] pending ${_pendingImageReplayLabel ?? 'image'} replay '
      'dropped ($reason)',
    );
    _pendingImageReplay = null;
    _pendingImageReplayAt = null;
    _pendingImageReplayLabel = null;
  }

  bool get _txReleaseReplayBlocked =>
      _audioTxOwnsGatt() || _speechLayoutPinned || _conversingRainbowHold;

  /// True when a Halo can take display writes right now (connected, not
  /// glassless). Lets callers skip work that only exists for the glass.
  bool get canSendToHaloDisplay => _canSendToHaloDisplay();

  /// Must-show glass work (a result image, the "+XP" coin, a mini-app's
  /// text): waits until speech / Audio TX free the glass, then runs
  /// [attempt] and returns true once it is on the glass.
  ///
  /// Unlike the parked TX-release replay this is owned by the caller: a
  /// session reset or a newer HUD cannot drop it, and the caller can time an
  /// on-screen hold from the moment it really showed. [attempt] must not park
  /// its own replay (use the `deferOnSkip: false` impls). The Audio TX flag
  /// can reach Dart a moment late, so a write the bus still skips is simply
  /// tried again. [waitWhile] holds the work back for other reasons (an
  /// encounter still on the glass); [stillWanted] false abandons it.
  @override
  Future<bool> showWhenGlassFree(
    String label,
    Future<bool> Function() attempt, {
    bool Function()? waitWhile,
    bool Function()? stillWanted,
    bool heavyRaster = false,
    bool drawsOverConversation = false,
    bool overSpeech = false,
    Duration maxWait = const Duration(seconds: 20),
  }) async {
    final started = DateTime.now();
    final deadline = started.add(maxWait);
    var waited = false;
    var failedTries = 0;
    while (true) {
      if (!ref.mounted || (stillWanted != null && !stillWanted())) {
        _log.info('[Display] $label dropped — no longer wanted');
        return false;
      }
      if (_haloDisplayDevice() == null) {
        return false;
      }
      // Images stop being sent once the app goes to the background.
      if (heavyRaster && !_allowsHeavyRaster()) {
        _log.info('[Display] $label dropped — app in the background');
        return false;
      }
      // The conversing rainbow hold lasts the whole conversation, not just
      // speech; work Lua draws over the current layout (the coin) ignores it.
      final blocked =
          (!overSpeech &&
              (_audioTxOwnsGatt() ||
                  _speechLayoutPinned ||
                  _displayState == _DisplayState.agentSpeaking)) ||
          (!drawsOverConversation && _conversingRainbowHold) ||
          _encounterCinematicHold > 0 ||
          (waitWhile?.call() ?? false);
      if (!blocked) {
        bool shown;
        try {
          shown = await attempt();
        } catch (e) {
          _log.warning('[Display] $label send failed: $e');
          shown = false;
        }
        if (shown) {
          if (waited) {
            _log.info(
              '[Display] $label shown after waiting '
              '${DateTime.now().difference(started).inMilliseconds}ms '
              'for the glass',
            );
          }
          return true;
        }
        // A free glass that still refused it: a late TX flag retries, a real
        // failure (decode, recovery) must not spin until [maxWait].
        failedTries++;
        if (failedTries >= _mustShowMaxFailedTries) {
          _log.warning(
            '[Display] $label not shown — $failedTries tries on a free glass',
          );
          return false;
        }
      }
      if (!DateTime.now().isBefore(deadline)) {
        _log.warning(
          '[Display] $label not shown — glass busy for ${maxWait.inSeconds}s',
        );
        return false;
      }
      waited = true;
      await Future<void>.delayed(_mustShowPollInterval);
    }
  }

  static const Duration _mustShowPollInterval = Duration(milliseconds: 100);

  /// Attempts on a glass that looked free before [showWhenGlassFree] gives up.
  static const int _mustShowMaxFailedTries = 5;

  /// [sendRasterizedText] that waits for the glass and reports delivery.
  Future<bool> showTextWhenGlassFree(
    String text, {
    bool Function()? stillWanted,
  }) {
    final hud = HaloIdleChrome.status(text);
    return showWhenGlassFree(
      'text "${text.length > 24 ? '${text.substring(0, 24)}…' : text}"',
      () => _enqueueDisplay(
        'showTextWhenGlassFree',
        () => _sendHudChromeImpl(hud, deferOnSkip: false),
        priority: DisplayTransactionPriority.displacing,
      ),
      stillWanted: stillWanted,
    );
  }

  /// [sendRasterizedImage] that waits for the glass and reports delivery.
  /// False at once when images cannot show (app in the background).
  /// [drawsOverConversation] shows it between replies of a conversation
  /// (still never while Noa speaks or Audio TX runs). [overSpeech] also
  /// shows it while Noa speaks and keeps it up through the reply until
  /// [releaseImageHold]. [inBackground] also sends it while the app is in
  /// the background (beside Noa's voice the link has room for it).
  /// [fullScreen] fills the round glass and hides the battery ring
  /// ([HaloLayout.photoLayout]) — for pictures, not avatars or badges.
  Future<bool> showImageWhenGlassFree(
    Uint8List imageBytes, {
    bool Function()? stillWanted,
    bool drawsOverConversation = false,
    bool overSpeech = false,
    bool inBackground = false,
    bool fullScreen = false,
    Duration maxWait = const Duration(seconds: 20),
    String label = 'image',
  }) async {
    if (!inBackground && !_allowsHeavyRaster()) {
      return false;
    }
    // Decoded once, off the display queue: retries reuse it.
    final TxSprite sprite;
    try {
      sprite = await _spriteFromImageBytes(imageBytes, fullScreen: fullScreen);
    } catch (e) {
      _log.warning('[Display] $label decode failed: $e');
      return false;
    }
    return showWhenGlassFree(
      label,
      () => _enqueueDisplay(
        'showImageWhenGlassFree',
        () => _sendRasterizedImageImpl(
          imageBytes,
          deferOnSkip: false,
          overSpeech: overSpeech,
          inBackground: inBackground,
          fullScreen: fullScreen,
          prepared: sprite,
        ),
      ),
      stillWanted: stillWanted,
      heavyRaster: !inBackground,
      drawsOverConversation: drawsOverConversation,
      overSpeech: overSpeech,
      maxWait: maxWait,
    );
  }

  /// True while an image sent by [showImageWhenGlassFree] is still on the
  /// glass (nothing has drawn over it since).
  bool get isImageOnGlass => _displayState == _DisplayState.imageLocked;

  /// Ends an image hold: clears the sprite and puts back what the glass
  /// should show now (conversation Listening, or the idle chrome). No-op when
  /// something else already replaced the image (Noa speaking, a new HUD).
  Future<void> releaseImageHold() {
    return _enqueueDisplay(
      'releaseImageHold',
      _releaseImageHoldImpl,
      priority: DisplayTransactionPriority.displacing,
    );
  }

  @override
  Future<void> _releaseImageHoldImpl() async {
    if (_displayState != _DisplayState.imageLocked) {
      return;
    }
    final overSpeech = _imageOverSpeech;
    _imageOverSpeech = false;
    _revertTimer?.cancel();
    // Released while Noa still speaks: back to the speaking wave.
    _displayState = overSpeech && ref.read(agentSpeakingProvider)
        ? _DisplayState.agentSpeaking
        : _DisplayState.idle;
    _currentLayout = null;
    final device = _haloDisplayDevice();
    if (device != null) {
      try {
        await _setLayout(_imageClearLayout, overSpeech: overSpeech);
        await Future<void>.delayed(
          DisplayLayoutDelays.afterSetLayoutBeforeClear,
        );
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.clearImageSpriteFlag,
              TxCode(value: 0).pack(),
              trafficClass: overSpeech ? BleTrafficClass.control : null,
            );
      } catch (e) {
        _log.fine('[Display] releaseImageHold clear non-fatal: $e');
      }
    }
    await _applyVisualState();
  }

  /// [sendRasterizedEncounter] that waits for the glass and reports delivery.
  Future<bool> showEncounterWhenGlassFree(
    Uint8List imageBytes,
    String text, {
    bool Function()? stillWanted,
  }) async {
    if (!_allowsHeavyRaster() || _haloDisplayDevice() == null) {
      return false;
    }
    final TxSprite sprite;
    try {
      sprite = await _spriteFromImageBytes(imageBytes);
    } catch (e) {
      _log.warning('[Display] encounter card "$text" decode failed: $e');
      return false;
    }
    return showWhenGlassFree(
      'encounter card "$text"',
      () => _enqueueDisplay(
        'showEncounterWhenGlassFree',
        () => _sendRasterizedEncounterSpriteImpl(
          sprite,
          text,
          deferOnSkip: false,
        ),
      ),
      stillWanted: stillWanted,
      heavyRaster: true,
    );
  }

  /// Starts (or extends) a light poll that replays skipped display work once
  /// Audio TX and the speech pin release. Stops on release or after
  /// [_txReleaseReplayMaxWait] — never polls forever.
  @override
  void _scheduleReplayAfterTxRelease(String reason) {
    _txReleaseReplayDeadline = DateTime.now().add(_txReleaseReplayMaxWait);
    if (_txReleaseReplayTimer != null) {
      return;
    }
    _log.fine('[Display] TX-release replay armed ($reason)');
    _txReleaseReplayTimer = Timer.periodic(_txReleasePollInterval, (timer) {
      final deadline = _txReleaseReplayDeadline;
      if (deadline == null || DateTime.now().isAfter(deadline)) {
        _cancelTxReleaseReplay();
        _dropPendingImageReplay('replay wait expired');
        return;
      }
      if (_txReleaseReplayBlocked || _haloDisplayDevice() == null) {
        return;
      }
      _cancelTxReleaseReplay();
      _commandQueue.enqueueUnawaited(
        'replayAfterTxRelease',
        _replaySkippedDisplay,
      );
    });
  }

  void _cancelTxReleaseReplay() {
    _txReleaseReplayTimer?.cancel();
    _txReleaseReplayTimer = null;
    _txReleaseReplayDeadline = null;
  }

  /// Newest wins: a skipped image replays unless a HUD was parked after it;
  /// a skipped layout is re-applied through the current visual state.
  Future<void> _replaySkippedDisplay() async {
    if (_txReleaseReplayBlocked) {
      // TX came back between the poll and this queued op — wait again.
      if (_pendingImageReplay != null ||
          _deferredHud != null ||
          _layoutReplayDue) {
        _scheduleReplayAfterTxRelease('still busy');
      }
      return;
    }
    final image = _pendingImageReplay;
    final imageAt = _pendingImageReplayAt;
    final imageLabel = _pendingImageReplayLabel;
    _pendingImageReplay = null;
    _pendingImageReplayAt = null;
    _pendingImageReplayLabel = null;
    final hudAt = _deferredHudAt;
    final imageFresh =
        image != null &&
        imageAt != null &&
        DateTime.now().difference(imageAt) <= _imageReplayTtl;
    final hudIsNewer =
        _deferredHud != null &&
        hudAt != null &&
        (imageAt == null || hudAt.isAfter(imageAt));
    if (imageFresh && !hudIsNewer) {
      _deferredHud = null;
      _deferredHudAt = null;
      _layoutReplayDue = false;
      _log.info('[Display] replaying ${imageLabel ?? 'image'} after TX');
      await image();
      return;
    }
    if (_deferredHud != null) {
      _layoutReplayDue = false;
      flushDeferredHud();
      return;
    }
    if (_layoutReplayDue) {
      _layoutReplayDue = false;
      await _applyVisualState();
    }
  }

  @override
  Future<void> _restoreIdleChrome() async {
    await _sendHudChromeImpl(
      HaloIdleChrome.capturing(
        showListeningHint: _idleShowListeningHint,
        capturingDot: _idleCapturingDot,
      ),
    );
  }

  /// Single resume path for deferred capturing hint / status TSB.
  Future<void> _restoreDeferredHeavyDisplayOnResume() async {
    if (_capturingHintRasterDeferred && _prefersCapturingHint) {
      await restoreCapturingHintNonBlocking(reason: 'app_resumed_hint');
      return;
    }
    final text = _deferredHeavyText;
    if (text == null || text.isEmpty) {
      return;
    }
    if (_speechLayoutPinned || _displayState == _DisplayState.agentSpeaking) {
      _log.fine('[Display] resume deferred text held — speech still active');
      return;
    }
    _deferredHeavyText = null;
    _capturingHintRasterDeferred = false;
    _log.info('[Display] resume deferred heavy text');
    await sendPersistentText(text);
  }
}
