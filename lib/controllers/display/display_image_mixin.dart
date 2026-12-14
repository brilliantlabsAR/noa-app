part of 'package:noa/controllers/display_controller.dart';

/// Picture and encounter sprites.
mixin _DisplayImageMixin on _$DisplayController, _DisplayStateMixin {
  Future<void> _transmitImageSpriteBlock({
    required BrilliantDevice device,
    required HaloDeviceBus bus,
    required TxImageSpriteBlock isb,
    bool overSpeech = false,
  }) async {
    final micContention = _expectsBleMicContention();
    final confirmed = await DisplayImagePipeline.transmitOnce(
      device: device,
      bus: bus,
      isb: isb,
      micContention: micContention,
      trafficClass: overSpeech ? BleTrafficClass.control : null,
    );
    if (confirmed == null) {
      // The bus skipped part of the image (Audio TX edge). Nothing partial
      // renders (Lua waits for every strip) and the next header starts a new
      // block, so no recovery — the caller replays after TX releases.
      throw const DisplayImageSkippedException();
    }
    if (confirmed) {
      return;
    }
    _log.severe(
      '_transmitImageSpriteBlock: ISB:ok not received — running recovery',
    );
    await _recoverImagePipeline(device: device, bus: bus);
    throw Exception(
      '_transmitImageSpriteBlock: ISB:ok not received — device recovered for next send',
    );
  }

  void clearTextLock() {
    if (_displayState == _DisplayState.textLocked) {
      _textRevertGeneration++;
      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;
    }
  }

  Future<void> clearEncounterDisplay() async {
    return _enqueueDisplay('clearEncounterDisplay', () async {
      _dropPendingImageReplay('encounter cleared');
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }

      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;

      await _clearEncounterSprites(device);

      await _restoreIdleChrome();
      _log.fine('clearEncounterDisplay: idle chrome restored');
    }, priority: DisplayTransactionPriority.urgent);
  }

  @override
  Future<void> restoreAfterEncounterExit({
    required bool vasCapturingMode,
  }) async {
    return _enqueueDisplay('restoreAfterEncounterExit', () async {
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }

      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;

      await _clearEncounterSprites(device);
      _prefersCapturingHint = vasCapturingMode;

      _log.info(
        '[Display] restoreAfterEncounterExit: vasCapturing=$vasCapturingMode',
      );

      resetForNewSession();
      _idleShowListeningHint = vasCapturingMode;
      _idleCapturingDot = true;
      _prefersCapturingHint = vasCapturingMode;
      await _pushCapturingListeningHintOrDefer(
        reason: 'restoreAfterEncounterExit',
      );
    }, priority: DisplayTransactionPriority.urgent);
  }

  @override
  Future<void> _clearEncounterSprites(BrilliantDevice device) async {
    final layout = _currentLayout;
    final bus = ref.read(haloDeviceBusProvider.notifier);

    if (layout == HaloLayout.textLayout ||
        layout == HaloLayout.encounterLayout) {
      try {
        await bus.send(
          device,
          DeviceProtocolFlags.clearTextSpriteFlag,
          TxCode(value: 0).pack(),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      } catch (e) {
        _log.warning('_clearEncounterSprites text: $e');
      }
    } else if (layout != null) {
      _log.fine(
        '_clearEncounterSprites: skipped CLEAR_TSB — layout=${layout.name}',
      );
    }

    if (layout == HaloLayout.encounterLayout ||
        layout == HaloLayout.imageLayout ||
        layout == HaloLayout.photoLayout) {
      try {
        await bus.send(
          device,
          DeviceProtocolFlags.clearImageSpriteFlag,
          TxCode(value: 0).pack(),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      } catch (e) {
        _log.warning('_clearEncounterSprites image: $e');
      }
    }

    _currentLayout = null;
  }

  /// Sends a single image to [HaloLayout.imageLayout].
  ///
  /// Accepts any format; decoded/resized to 128×128. No revert timer —
  /// image persists until [clearImageDisplay] is called.
  Future<void> sendRasterizedImage(Uint8List imageBytes) async {
    return _enqueueDisplay(
      'sendRasterizedImage',
      () => _sendRasterizedImageImpl(imageBytes),
    );
  }

  /// Returns true once the image is on the glass. With [deferOnSkip] false a
  /// skipped send is not parked for replay — [showWhenGlassFree] retries.
  /// [overSpeech] sends while Halo Audio TX plays and holds the picture
  /// through Noa's reply ([showImageWhenGlassFree]).
  @override
  Future<bool> _sendRasterizedImageImpl(
    Uint8List imageBytes, {
    bool deferOnSkip = true,
    bool overSpeech = false,
    bool inBackground = false,
    bool fullScreen = false,
    TxSprite? prepared,
  }) async {
    final device = _haloDisplayDevice();
    if (device == null) {
      return false;
    }

    if (!inBackground &&
        await _deferHeavyRasterIfBackground(
          reason: 'sendRasterizedImage',
          isImageOrEncounter: true,
        )) {
      return false;
    }

    // This image is now the newest intent: an older skipped one must not
    // replay over it later.
    _dropPendingImageReplay('newer image');
    if (_audioTxOwnsGatt() && !overSpeech) {
      if (deferOnSkip) {
        _deferImageUntilTxRelease(
          'sendRasterizedImage',
          () => _sendRasterizedImageImpl(imageBytes, fullScreen: fullScreen),
        );
      }
      return false;
    }

    _revertTimer?.cancel();
    _displayState = _DisplayState.imageLocked;
    _imageOverSpeech = overSpeech;
    _imageFullScreen = fullScreen;
    _notifyCapturingDisplayActivity();

    final TxSprite sprite;
    try {
      sprite =
          prepared ??
          await _spriteFromImageBytes(imageBytes, fullScreen: fullScreen);
    } catch (e, stack) {
      _log.warning('sendRasterizedImage: sprite decode failed: $e', e, stack);
      _displayState = _DisplayState.idle;
      await _applyVisualState();
      return false;
    }

    _currentLayout = null;
    _currentKind = null;
    if (fullScreen) {
      // Same image pipeline in Lua, on the ring-less full-screen layout.
      await _setLayout(HaloLayout.photoLayout, overSpeech: overSpeech);
      if (_currentLayout == HaloLayout.photoLayout) {
        _currentKind = HaloDisplayKind.image;
      }
    } else {
      await _ensureKind(HaloDisplayKind.image, overSpeech: overSpeech);
    }
    await Future<void>.delayed(DisplayLayoutDelays.afterSetLayoutBeforeIsb);

    final bus = ref.read(haloDeviceBusProvider.notifier);
    final isb = TxImageSpriteBlock(
      image: sprite,
      spriteLineHeight: 16,
      progressiveRender: false,
      updatable: false,
    );
    _log.info('sendRasterizedImage: ${isb.spriteLines.length} image strip(s)');

    try {
      await _transmitImageSpriteBlock(
        device: device,
        bus: bus,
        isb: isb,
        overSpeech: overSpeech,
      );
      _log.info('sendRasterizedImage: done');
      _markImageOrEncounterVisible();
      // Expire latched image so capturing idle / standby is not blocked forever.
      _revertTimer?.cancel();
      _revertTimer = Timer(DisplayLayoutDelays.imageLockRevert, () {
        if (_displayState != _DisplayState.imageLocked) {
          return;
        }
        _commandQueue.enqueueUnawaited('imageLockRevert', () async {
          if (_displayState != _DisplayState.imageLocked) {
            return;
          }
          // Held over Noa's voice: clear it beside Audio TX and go back to
          // the speech HUD (the plain path below would be skipped mid-reply
          // and leave the picture under a later speech-wave message).
          if (_imageHeldOverSpeech) {
            _log.info('[Display] imageLock expired — releasing voice picture');
            await _releaseImageHoldImpl();
            return;
          }
          _log.info(
            '[Display] imageLock expired — clearing image / restoring hint',
          );
          _displayState = _DisplayState.idle;
          _currentLayout = null;
          try {
            await _setLayout(_imageClearLayout);
            await Future<void>.delayed(
              DisplayLayoutDelays.afterSetLayoutBeforeClear,
            );
            final d = _haloDisplayDevice();
            if (d != null) {
              await ref
                  .read(haloDeviceBusProvider.notifier)
                  .send(
                    d,
                    DeviceProtocolFlags.clearImageSpriteFlag,
                    TxCode(value: 0).pack(),
                  );
            }
          } catch (e) {
            _log.fine('[Display] imageLock clear non-fatal: $e');
          }
          await _restoreIdleChrome();
        });
      });
      return true;
    } on DisplayImageSkippedException {
      _displayState = _DisplayState.idle;
      if (deferOnSkip) {
        _deferImageUntilTxRelease(
          'sendRasterizedImage',
          () => _sendRasterizedImageImpl(imageBytes, fullScreen: fullScreen),
        );
      }
      return false;
    } catch (e, stack) {
      _log.warning('sendRasterizedImage: send failed: $e', e, stack);
      if (!e.toString().contains('device recovered')) {
        await _recoverImagePipeline(device: device, bus: bus);
      }
      return false;
    }
  }

  Future<void> clearImageDisplay() async {
    return _enqueueDisplay('clearImageDisplay', () async {
      _dropPendingImageReplay('image cleared');
      // A picture held over Noa's voice: clear it through Audio TX and put
      // the speech HUD back (a plain clear would leave a blank glass).
      if (_imageHeldOverSpeech) {
        await _releaseImageHoldImpl();
        return;
      }
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }

      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;
      _currentLayout = null;

      await _setLayout(_imageClearLayout);
      await Future<void>.delayed(DisplayLayoutDelays.afterSetLayoutBeforeClear);

      try {
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.clearImageSpriteFlag,
              TxCode(value: 0).pack(),
            );
      } catch (e) {
        _log.warning('clearImageDisplay: $e');
      }
    }, priority: DisplayTransactionPriority.urgent);
  }

  Future<void> clearTextDisplay() async {
    return _enqueueDisplay('clearTextDisplay', () async {
      final device = _haloDisplayDevice();
      if (device == null) {
        return;
      }
      _revertTimer?.cancel();
      _displayState = _DisplayState.idle;
      _currentLayout = null;

      try {
        await ref
            .read(haloDeviceBusProvider.notifier)
            .send(
              device,
              DeviceProtocolFlags.clearTextSpriteFlag,
              TxCode(value: 0).pack(),
            );
      } catch (e) {
        _log.warning('clearTextDisplay: $e');
      }
    }, priority: DisplayTransactionPriority.displacing);
  }

  /// Circle mask constants — calibrated for 128×128 encounter images.
  /// The mask radius (110) matches BgView's INNER_RADIUS so the image fits
  /// cleanly within the battery ring. The center offsets match BgView CX/CY
  /// relative to the image's position on screen.
  static const int _maskImageSize = 128;

  static const int _maskCx = 63; // horizontal center (imageSize/2 - 1)

  static const int _maskCy =
      18; // effective vertical center within the image crop

  static const int _maskRadius = 110; // matches BgView INNER_RADIUS

  /// Converts raw [imageBytes] (any format: JPEG, RGBA PNG, indexed PNG etc.)
  /// into a [TxSprite] ready to send to the glasses.
  ///
  /// Steps:
  ///   1. Decodes the image using the `image` package (handles any format).
  ///   2. Resizes to [_maskImageSize]×[_maskImageSize] using nearest-neighbor
  ///      (preserves pixel-art sharpness; no-op if image is already that size).
  ///   3. Re-encodes to PNG and calls [TxSprite.fromImageBytes] which
  /// Converts [imageBytes] into a [TxSprite]. Decode/resize runs off-thread via
  /// [compute()]; quantization runs on the main isolate (EXC_BAD_ACCESS on iOS
  /// when run in an isolate).
  @override
  Future<TxSprite> _spriteFromImageBytes(
    Uint8List imageBytes, {
    bool fullScreen = false,
  }) async {
    if (!fullScreen) {
      final pngBytes = await compute(_preprocessImageToPng, imageBytes);
      return TxSprite.fromImageBytes(imageBytes: pngBytes);
    }
    final pngBytes = await compute(_preprocessPhotoToPng, imageBytes);
    // Quantized on this isolate: log the cost so a main-thread stall shows
    // up in device logs.
    final sw = Stopwatch()..start();
    final sprite = TxSprite.fromImageBytes(imageBytes: pngBytes);
    _log.info(
      '[Display] full-screen picture quantized in ${sw.elapsedMilliseconds}ms',
    );
    return sprite;
  }

  /// Apply a circular mask to the bottom of the image to avoid drawing over the
  /// circular boundary in the encounter layout.
  /// The input byte array is one byte per pixel with a palette index 0..15.
  @override
  Uint8List _applyCircleMask(Uint8List pixels) {
    const int r2 = _maskRadius * _maskRadius;

    for (int y = 107; y < _maskImageSize; y++) {
      final int dy = y - _maskCy;
      final int dx = sqrt((r2 - dy * dy).toDouble()).floor();
      final int xMin = (_maskCx - dx).clamp(0, _maskImageSize);
      final int xMax = (_maskCx + dx + 1).clamp(0, _maskImageSize);

      final int rowOffset = y * _maskImageSize;
      pixels.fillRange(rowOffset, rowOffset + xMin, 0);
      pixels.fillRange(rowOffset + xMax, rowOffset + _maskImageSize, 0);
    }
    return pixels;
  }

  /// Sends an image (any format) + text as an encounter to the glasses.
  ///
  /// [imageBytes] can be any image format — JPEG, full-colour PNG, or
  /// pre-indexed PNG. This method handles resize to 128×128 and colour
  /// reduction to 16 colours internally.
  ///
  /// If you already have a [TxSprite] prepared
  /// indexed PNG you built ahead of time), use [sendRasterizedEncounterSprite]
  /// instead to skip the byte-processing step.
  Future<void> sendRasterizedEncounter(
    Uint8List imageBytes,
    String text, {
    int width = 146,
    int lineHeight = 20,
    int fontSize = 16,
    int maxDisplayLines = 3,
    String fontFamily = AppFonts.pixel,
  }) async {
    return _enqueueDisplay('sendRasterizedEncounter', () async {
      _log.info(
        'sendRasterizedEncounter: start text="$text" imageBytes=${imageBytes.length}b',
      );
      final sprite = await _spriteFromImageBytes(imageBytes);
      await _sendRasterizedEncounterSpriteImpl(
        sprite,
        text,
        width: width,
        lineHeight: lineHeight,
        fontSize: fontSize,
        maxDisplayLines: maxDisplayLines,
        fontFamily: fontFamily,
      );
    });
  }

  Future<void> sendRasterizedEncounterSprite(
    TxSprite sprite,
    String text, {
    int width = 146,
    int lineHeight = 20,
    int fontSize = 16,
    int maxDisplayLines = 3,
    String fontFamily = AppFonts.pixel,
  }) async {
    return _enqueueDisplay(
      'sendRasterizedEncounterSprite',
      () => _sendRasterizedEncounterSpriteImpl(
        sprite,
        text,
        width: width,
        lineHeight: lineHeight,
        fontSize: fontSize,
        maxDisplayLines: maxDisplayLines,
        fontFamily: fontFamily,
      ),
    );
  }

  /// Returns true once the card is on the glass. With [deferOnSkip] false a
  /// skipped send is not parked for replay — [showWhenGlassFree] retries.
  @override
  Future<bool> _sendRasterizedEncounterSpriteImpl(
    TxSprite sprite,
    String text, {
    int width = 146,
    int lineHeight = 20,
    int fontSize = 16,
    int maxDisplayLines = 3,
    String fontFamily = AppFonts.pixel,
    bool deferOnSkip = true,
    bool inBackground = false,
  }) async {
    final device = _haloDisplayDevice();
    if (device == null) {
      _log.warning('sendRasterizedEncounterSprite: no reachable Halo');
      return false;
    }

    // [inBackground]: a game invite card is sent with the app in the
    // background too (idle glass, no audio on the link), like a Noa picture.
    if (!inBackground &&
        await _deferHeavyRasterIfBackground(
          reason: 'sendRasterizedEncounter',
          text: text,
          isImageOrEncounter: true,
        )) {
      return false;
    }

    _dropPendingImageReplay('newer encounter');
    // A real encounter card replaces a timed invite card: its restore must
    // not wipe the encounter.
    _gameInviteCardTimer?.cancel();
    _gameInviteCardTimer = null;
    Future<void> replay() => _sendRasterizedEncounterSpriteImpl(
      sprite,
      text,
      width: width,
      lineHeight: lineHeight,
      fontSize: fontSize,
      maxDisplayLines: maxDisplayLines,
      fontFamily: fontFamily,
    );
    if (_audioTxOwnsGatt()) {
      if (deferOnSkip) {
        _deferImageUntilTxRelease('sendRasterizedEncounter', replay);
      }
      return false;
    }

    _log.info('sendRasterizedEncounterSprite: start text="$text"');
    _displayState = _DisplayState.encounterLocked;
    _notifyCapturingDisplayActivity();
    _revertTimer?.cancel();

    final maskedPixels = _applyCircleMask(sprite.pixelData);
    final maskedSprite = TxSprite(
      width: sprite.width,
      height: sprite.height,
      numColors: sprite.numColors,
      paletteData: sprite.paletteData,
      pixelData: maskedPixels,
    );
    final isb = TxImageSpriteBlock(
      image: maskedSprite,
      spriteLineHeight: 16,
      progressiveRender: false,
      updatable: false,
    );

    await _ensureKind(HaloDisplayKind.encounter);
    await Future<void>.delayed(DisplayLayoutDelays.afterSetLayoutBeforeIsb);

    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(
          device,
          DeviceProtocolFlags.clearImageSpriteFlag,
          TxCode(value: 0).pack(),
        );
    await ref
        .read(haloDeviceBusProvider.notifier)
        .send(
          device,
          DeviceProtocolFlags.clearTextSpriteFlag,
          TxCode(value: 0).pack(),
        );
    await Future<void>.delayed(DisplayLayoutDelays.afterClearBeforeContent);

    _log.info(
      'sendRasterizedEncounterSprite: ${isb.spriteLines.length} image strip(s)',
    );
    final bus = ref.read(haloDeviceBusProvider.notifier);
    try {
      await _transmitImageSpriteBlock(device: device, bus: bus, isb: isb);
    } on DisplayImageSkippedException {
      _displayState = _DisplayState.idle;
      if (deferOnSkip) {
        _deferImageUntilTxRelease('sendRasterizedEncounter', replay);
      }
      return false;
    } catch (e, stack) {
      _log.warning(
        'sendRasterizedEncounterSprite: ISB send failed: $e',
        e,
        stack,
      );
      await _recoverImagePipeline(
        device: device,
        bus: bus,
        clearOnLayout: HaloLayout.encounterLayout,
      );
      return false;
    }

    if (text.isEmpty) {
      _log.info('sendRasterizedEncounterSprite: image-only done (no text)');
      _markImageOrEncounterVisible();
      return true;
    }

    await _sendHudChromeImpl(HaloIdleChrome.encounterName(text));
    _displayState = _DisplayState.encounterLocked;
    _log.info('sendRasterizedEncounterSprite: done');
    _markImageOrEncounterVisible();
    return true;
  }
}
