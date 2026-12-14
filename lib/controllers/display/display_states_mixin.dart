part of 'package:noa/controllers/display_controller.dart';

/// Layout states, the conversing avatar card, idle greeting and game invite cards.
mixin _DisplayStatesMixin on _$DisplayController, _DisplayStateMixin {
  /// Sets the background layout, which is overridden if speech wave or high-priority items are active.
  Future<void> setBaseLayout(HaloLayout layout) async {
    return _enqueueDisplay('setBaseLayout', () async {
      _baseLayout = layout;
      await _applyVisualState();
    });
  }

  @override
  Future<void> activateSpeechLayout() async {
    return _enqueueDisplay(
      'activateSpeechLayout',
      _activateSpeechLayoutImpl,
      priority: DisplayTransactionPriority.displacing,
    );
  }

  Future<void> _activateSpeechLayoutImpl() async {
    _cancelDeferredCapturingHint(reason: 'activateSpeechLayout');
    _baseLayout = HaloLayout.speechLayout;
    if (_imageHeldOverSpeech) {
      return;
    }
    await _ensureKind(HaloDisplayKind.speech, allowDuringSpeechPin: true);
  }

  // ===========================================================================
  // Semantic session-state transitions
  //
  // Callers express INTENT — DisplayController owns the correct BLE sequence.
  //
  // Rule: every method that changes the Halo session display state MUST live
  // here. No external code should call resetForNewSession + setBaseLayout +
  // sendRasterizedText* in a sequence — that knowledge belongs only in this
  // class.
  // ===========================================================================

  /// Transition to **Idle** display.
  ///
  /// Sequence: reset cache → textLayout → "idle..." status text.
  Future<void> enterIdleState() async {
    return _enqueueDisplay('enterIdleState', () async {
      if (_audioTxOwnsGatt()) {
        _log.info('[Display] enterIdleState skipped — Audio TX owns GATT');
        return;
      }
      resetForNewSession();
      await _sendHudChromeImpl(HaloIdleChrome.status('idle...'));
    }, priority: DisplayTransactionPriority.displacing);
  }

  Future<void> enterInitializingState() async {
    return _enqueueDisplay('enterInitializingState', () async {
      if (_audioTxOwnsGatt()) {
        _log.info(
          '[Display] enterInitializingState skipped — Audio TX owns GATT',
        );
        return;
      }
      resetForNewSession();
      await _sendHudChromeImpl(HaloIdleChrome.status('initializing...'));
    }, priority: DisplayTransactionPriority.displacing);
  }

  Future<void> enterJoiningState() async {
    return _enqueueDisplay('enterJoiningState', () async {
      await _sendHudChromeImpl(HaloIdleChrome.status('joining...'));
    }, priority: DisplayTransactionPriority.displacing);
  }

  Future<void> enterLeavingState() async {
    return _enqueueDisplay('enterLeavingState', () async {
      await _sendHudChromeImpl(HaloIdleChrome.status('leaving...'));
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Conversing HUD. Wake-word / tap: the player's avatar card for
  /// [_conversingCardHold], then SpeechLayout with a static rainbow +
  /// "Listening". TTS later sends 0x70 to animate; stop 0x70 freezes the
  /// rainbow (no blank).
  ///
  /// The card is one packet from Lua's avatar slot, so this returns as fast
  /// as before and the mic is untouched. Anything that writes the HUD or
  /// layout in the meantime (Thinking, Noa speaking, a new session) takes
  /// the glass and the timed hand-off is dropped. No slot, Audio TX, speech
  /// pin, or an encounter cinematic → straight to "Listening" as before.
  ///
  /// Must run even while Audio TX owns GATT (listening cue / TTS). Speech
  /// chrome is sent as control traffic so OLED wakes from pulse power_save.
  Future<void> enterConversingState({bool capturingDot = false}) async {
    return _enqueueDisplay('enterConversingState', () async {
      _cancelDeferredCapturingHint(reason: 'enterConversingState');
      resetForNewSession();
      _idleCapturingDot = false;
      _prefersCapturingHint = false;
      _conversingRainbowHold = true;
      _baseLayout = HaloLayout.speechLayout;
      if (await _showConversingAvatarCard()) {
        _awaitConversingCardShown();
        return;
      }
      await _pushConversingListening();
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Card packet sent: wait for the glass to confirm it before the hold
  /// runs; fall back to arming after [_conversingCardAckWait].
  void _awaitConversingCardShown() {
    _conversingCardAckTimer?.cancel();
    final shownAt = _avatarCardShownAt;
    _avatarCardShownAt = null;
    if (shownAt != null &&
        DateTime.now().difference(shownAt) < _conversingCardAckWait) {
      _log.info('[Display] avatar card ack arrived first — hold from now');
      _armConversingCardTimer();
      return;
    }
    final gen = ++_conversingCardGen;
    _conversingCardAckTimer = Timer(_conversingCardAckWait, () {
      _conversingCardAckTimer = null;
      if (gen != _conversingCardGen) {
        return;
      }
      _log.info('[Display] avatar card ack not seen — hold from send');
      _armConversingCardTimer();
    });
  }

  /// Lua drew the card (`AVC:shown`): the hold starts now.
  void _onAvatarCardShown() {
    final timer = _conversingCardAckTimer;
    if (timer == null) {
      // Nothing waiting yet: remember it for the wait that follows.
      _avatarCardShownAt = DateTime.now();
      _log.info('[Display] avatar card ack seen before the wait was armed');
      return;
    }
    timer.cancel();
    _conversingCardAckTimer = null;
    _log.info('[Display] avatar card on glass — hold started');
    _armConversingCardTimer();
  }

  /// SpeechLayout + static rainbow + "Listening" (the conversing idle HUD).
  Future<void> _pushConversingListening() async {
    await _activateSpeechLayoutImpl();
    await _sendSpeechWave(mode: 2);
    await _sendHudChromeImpl(
      const HudChromeRequest(
        text: 'Listening',
        capturingDot: false,
        kind: HaloDisplayKind.speech,
        persist: true,
      ),
    );
  }

  /// One-packet avatar card from Lua's slot. True only when the packet left
  /// the bus; the phone-side layout record then says EncounterLayout so the
  /// next speech HUD re-sends SET_LAYOUT.
  Future<bool> _showConversingAvatarCard() async {
    final device = _haloDisplayDevice();
    if (device == null || _avatarCachedKey == null) {
      return false;
    }
    if (_audioTxOwnsGatt() ||
        _speechLayoutPinned ||
        _encounterCinematicHold > 0 ||
        ref.read(agentSpeakingProvider)) {
      return false;
    }
    try {
      final sent = await ref
          .read(haloDeviceBusProvider.notifier)
          .send(
            device,
            DeviceProtocolFlags.showAvatarFlag,
            // No card text. A zero-length payload would not leave the BLE
            // layer at all; Lua trims the space away.
            Uint8List.fromList(utf8.encode(' ')),
            trafficClass: BleTrafficClass.control,
          );
      if (!sent) {
        return false;
      }
    } catch (e) {
      _log.warning('[Display] avatar card send failed: $e');
      return false;
    }
    _currentLayout = HaloLayout.encounterLayout;
    _currentKind = HaloDisplayKind.encounter;
    // Not latched: Thinking / speaking must replace it at once.
    _displayState = _DisplayState.idle;
    _log.info('[Display] avatar card shown (wake)');
    return true;
  }

  /// Hands the glass from the avatar card to "Listening" after
  /// [_conversingCardHold], unless something else drew in between.
  void _armConversingCardTimer() {
    _conversingCardTimer?.cancel();
    final gen = ++_conversingCardGen;
    _conversingCardTimer = Timer(_conversingCardHold, () {
      _conversingCardTimer = null;
      if (gen != _conversingCardGen) {
        return;
      }
      _commandQueue.enqueueUnawaited('conversingCardListening', () async {
        if (gen != _conversingCardGen) {
          return;
        }
        await _pushConversingListening();
      });
    });
  }

  /// Idle greeting: the player's avatar card from Lua's slot with [text] for
  /// [_idleGreetingHold], then back to the capturing idle HUD. Only while the
  /// glass is idle, so it never covers Noa, a note, an image or an
  /// encounter; any later HUD or layout write takes the glass and the
  /// restore is dropped. True when the card packet left the bus.
  ///
  /// Does not require [isShowingCapturingIdleHint]: that preference is
  /// cleared by several idle-chrome restores and is never set after a brief
  /// standby wake, which blocked the greeting for most of a session.
  /// True when the idle greeting has an avatar to show: the slot already
  /// holds it, or a loaded sprite can fill it. False means a standby wake
  /// for the greeting would show nothing.
  bool get canShowIdleAvatarGreeting =>
      _avatarCachedKey != null ||
      (_conversingAvatarSprite != null && _conversingAvatarKey != null);

  /// Fills an empty avatar slot for the greeting and waits for the upload, so
  /// one standby wake can fill and show. True when the slot holds the avatar.
  Future<bool> prepareIdleAvatarGreeting() async {
    if (_avatarCachedKey == null) {
      await _ensureConversingAvatarCached(allowBackground: true);
    }
    return _avatarCachedKey != null;
  }

  Future<bool> showIdleAvatarGreeting(String text) async {
    if (_haloDisplayDevice() == null ||
        _conversingRainbowHold ||
        _encounterCinematicHold > 0 ||
        _displayState != _DisplayState.idle) {
      _log.fine('[Display] idle greeting skipped — glass not idle');
      return false;
    }
    if (_avatarCachedKey == null) {
      // Fill the slot now (also with the phone locked: the greeting is the
      // only cue that needs it then); the next tick can use it.
      _log.info('[Display] idle greeting waits — avatar slot empty, filling');
      unawaited(_ensureConversingAvatarCached(allowBackground: true));
      return false;
    }
    return _enqueueDisplay('showIdleAvatarGreeting', () async {
      final device = _haloDisplayDevice();
      if (device == null ||
          _avatarCachedKey == null ||
          _audioTxOwnsGatt() ||
          _speechLayoutPinned ||
          _conversingRainbowHold ||
          _encounterCinematicHold > 0 ||
          _displayState != _DisplayState.idle ||
          ref.read(agentSpeakingProvider) ||
          ref.read(isNoteTakingActiveProvider)) {
        return false;
      }
      try {
        final sent = await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.showAvatarFlag,
              Uint8List.fromList(utf8.encode(text)),
              trafficClass: BleTrafficClass.control,
            );
        if (!sent) {
          return false;
        }
      } catch (e) {
        _log.warning('[Display] idle greeting send failed: $e');
        return false;
      }
      _currentLayout = HaloLayout.encounterLayout;
      _currentKind = HaloDisplayKind.encounter;
      final gen = ++_conversingCardGen;
      _idleGreetingTimer?.cancel();
      _idleGreetingTimer = Timer(_idleGreetingHold, () {
        _idleGreetingTimer = null;
        if (gen != _conversingCardGen) {
          return;
        }
        unawaited(
          enterCapturingState(
            showListeningHint: _idleShowListeningHint,
            capturingDot: _idleCapturingDot,
          ),
        );
      });
      _log.info('[Display] idle avatar greeting "$text"');
      return true;
    });
  }

  /// Incoming game invite (NPC or PvP challenger): the inviter's portrait
  /// with [text] above it for [_gameInviteCardHold], then back to the idle
  /// HUD. Idle glass only — never over a conversation, a memory capture, a
  /// match or a picture; waits up to [_gameInviteCardMaxWait] for the glass
  /// to go idle, else drops (the phone notification still shows). Any later
  /// HUD or layout write takes the glass and the restore is dropped.
  /// Sent with the app in the background too; the caller wakes standby
  /// first ([StandbyCoordinator.wakeForGlance]), a standby glass stays dark.
  Future<bool> showGameInviteCard(
    Uint8List imageBytes,
    String text, {
    bool Function()? stillWanted,
  }) async {
    if (_haloDisplayDevice() == null) {
      return false;
    }
    final TxSprite sprite;
    try {
      sprite = await _spriteFromImageBytes(imageBytes);
    } catch (e) {
      _log.warning('[Display] game invite card "$text" decode failed: $e');
      return false;
    }
    // Standby keeps the link but the glass is dark: never wake it for an
    // invite (the phone notification carries it).
    bool glassBusy() =>
        _displayState != _DisplayState.idle ||
        _conversingRainbowHold ||
        ref.read(agentSpeakingProvider) ||
        ref.read(isNoteTakingActiveProvider) ||
        ref.read(standbyCoordinatorProvider.notifier).isInStandby;
    return showWhenGlassFree(
      'game invite card "$text"',
      () => _enqueueDisplay('showGameInviteCard', () async {
        if (glassBusy()) {
          return false;
        }
        final shown = await _sendRasterizedEncounterSpriteImpl(
          sprite,
          text,
          deferOnSkip: false,
          inBackground: true,
        );
        if (!shown) {
          return false;
        }
        final gen = _conversingCardGen;
        _gameInviteCardTimer?.cancel();
        _gameInviteCardTimer = Timer(_gameInviteCardHold, () {
          _gameInviteCardTimer = null;
          // The player opened the invite (its own portrait) or anything else
          // drew since: leave the glass to its new owner.
          if (gen != _conversingCardGen ||
              _displayState != _DisplayState.encounterLocked) {
            return;
          }
          unawaited(
            enterCapturingState(
              showListeningHint: _idleShowListeningHint,
              capturingDot: _idleCapturingDot,
            ),
          );
        });
        return true;
      }),
      waitWhile: glassBusy,
      stillWanted: stillWanted,
      maxWait: _gameInviteCardMaxWait,
    );
  }

  /// Lua had no avatar in its slot for a card we just asked for: show
  /// "Listening" now instead of after the hold, and refill the slot.
  void _onAvatarCardMissing() {
    _avatarCachedKey = null;
    final ack = _conversingCardAckTimer;
    ack?.cancel();
    _conversingCardAckTimer = null;
    final timer = _conversingCardTimer;
    if (timer != null || ack != null) {
      timer?.cancel();
      _conversingCardTimer = null;
      final gen = _conversingCardGen;
      _commandQueue.enqueueUnawaited('conversingCardFallback', () async {
        if (gen != _conversingCardGen) {
          return;
        }
        await _pushConversingListening();
      });
    }
    unawaited(_ensureConversingAvatarCached());
  }

  /// The player's avatar for the wake-word card. Rasterized once here (the
  /// quantize step stays on the main isolate, see [_spriteFromImageBytes]);
  /// [key] changes when the avatar does. Null clears the card.
  Future<void> setConversingAvatar(Uint8List? bytes, {String? key}) async {
    if (bytes == null || bytes.isEmpty || key == null || key.isEmpty) {
      _conversingAvatarSprite = null;
      _conversingAvatarKey = null;
      return;
    }
    if (key == _conversingAvatarKey && _conversingAvatarSprite != null) {
      return;
    }
    try {
      final sprite = await _spriteFromImageBytes(bytes);
      final masked = TxSprite(
        width: sprite.width,
        height: sprite.height,
        numColors: sprite.numColors,
        paletteData: sprite.paletteData,
        pixelData: _applyCircleMask(sprite.pixelData),
      );
      _conversingAvatarSprite = masked;
      _conversingAvatarKey = key;
    } catch (e) {
      _log.warning('[Display] conversing avatar rasterize failed: $e');
      return;
    }
    unawaited(_ensureConversingAvatarCached());
  }

  /// Re-checks the Lua avatar slot (Halo connected, session idle).
  void syncConversingAvatarCache() {
    unawaited(_ensureConversingAvatarCached());
  }

  /// Uploads the avatar sprite into Lua's slot when the glasses do not hold
  /// this key yet. Queued as content so it never jumps a HUD; the strips are
  /// paced for mic contention like any image. Skipped under Audio TX or in
  /// the background and retried at the next idle entry. [allowBackground]
  /// lets the idle greeting fill an empty slot with the phone locked; it
  /// still never runs under Audio TX.
  @override
  Future<void> _ensureConversingAvatarCached({bool allowBackground = false}) {
    final pending = _avatarUploadInFlight;
    if (pending != null) {
      return pending;
    }
    final sprite = _conversingAvatarSprite;
    final key = _conversingAvatarKey;
    if (sprite == null || key == null || key == _avatarCachedKey) {
      return Future<void>.value();
    }
    if (_haloDisplayDevice() == null) {
      return Future<void>.value();
    }
    final run = _enqueueDisplay('cacheConversingAvatar', () async {
      if (key != _conversingAvatarKey || key == _avatarCachedKey) {
        return;
      }
      final device = _haloDisplayDevice();
      if (device == null ||
          _audioTxOwnsGatt() ||
          (!allowBackground && !_allowsHeavyRaster())) {
        _log.fine('[Display] avatar slot upload deferred');
        return;
      }
      final isb = TxImageSpriteBlock(
        image: sprite,
        spriteLineHeight: 16,
        progressiveRender: false,
        updatable: false,
      );
      final bus = ref.read(haloDeviceBusProvider.notifier);
      try {
        final ok = await DisplayImagePipeline.transmitOnce(
          device: device,
          bus: bus,
          isb: isb,
          micContention: _expectsBleMicContention(),
          flag: DeviceProtocolFlags.avatarCacheFlag,
          okToken: 'AVC:ok',
        );
        if (ok == true) {
          _avatarCachedKey = key;
          _log.info(
            '[Display] avatar slot filled (${isb.spriteLines.length} strips)',
          );
        } else {
          _log.info('[Display] avatar slot upload not confirmed (ok=$ok)');
        }
      } catch (e) {
        _log.warning('[Display] avatar slot upload failed: $e');
      }
    });
    _avatarUploadInFlight = run.whenComplete(() {
      _avatarUploadInFlight = null;
    });
    return _avatarUploadInFlight!;
  }
}
