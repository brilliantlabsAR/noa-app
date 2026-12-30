part of 'package:noa/controllers/display_controller.dart';

const Duration _imageReplayTtl = Duration(seconds: 20);

const Duration _txReleasePollInterval = Duration(milliseconds: 200);

const Duration _txReleaseReplayMaxWait = Duration(seconds: 30);

const Duration _conversingCardHold = Duration(seconds: 3);

const Duration _idleGreetingHold = Duration(seconds: 8);

const Duration _gameInviteCardHold = Duration(seconds: 8);

const Duration _gameInviteCardMaxWait = Duration(seconds: 10);

const Duration _conversingCardAckWait = Duration(milliseconds: 1500);

bool _isCapturingHintText(String text) {
  return HaloIdleChrome.isCapturingIdleHint(text);
}

String _truncateForHaloText(String text, {int maxChars = 48}) {
  if (text.length <= maxChars) {
    return text;
  }
  return '${text.substring(0, maxChars - 1)}…';
}

/// Fields shared by [DisplayController] and its part mixins.
mixin _DisplayStateMixin on _$DisplayController {
  // Last status line rendered so we can reassert if needed
  String? _lastStatusText;

  /// Last "App running" line, shown again when Halo wakes from standby
  /// mid-run (its wake starts from an empty screen).
  String? _programStatusLine;

  /// Layout writes so far, and the last HUD text sent with the count at that
  /// time: the same text with no layout write since is still on the glass.
  int _layoutWrites = 0;
  String? _lastHudText;
  int _lastHudLayoutWrites = -1;

  String? _lastStatusEmoji;

  DateTime? _statusLockUntil;

  HaloLayout? _currentLayout;

  // Display priority state machine
  _DisplayState _displayState = _DisplayState.idle;

  int _textRevertGeneration = 0;

  Timer? _revertTimer;

  HaloLayout _baseLayout = HaloLayout.textLayout;

  /// Strict FIFO for every Halo display transaction.
  final DisplayCommandQueue _commandQueue = DisplayCommandQueue();

  /// Keeps image/encounter visible briefly before text/speech replaces it.
  final DisplayContentHold _contentHold = DisplayContentHold();

  bool _hardRecoverScheduled = false;

  /// VAS capturing UI — recovery returns here instead of speechLayout.
  bool _prefersCapturingHint = false;

  /// Coalesce standby/rejoin capturing-hint restores (avoid thrash).
  bool _capturingHintRestoreInFlight = false;

  /// Background layout-only capturing — full "Say Hey Noa" sprite pending resume.
  bool _capturingHintRasterDeferred = false;

  /// Latest heavy text skipped while backgrounded (TSB). Restored on resume
  /// when not superseded by conversing / speech layout.
  String? _deferredHeavyText;

  /// Pinned on [armSpeechPresentationBeforeTx] until speech ends: transcript
  /// text pushes are deferred so the layout never flaps textLayout ↔
  /// speechLayout mid-utterance (each flap is BLE display traffic + Halo
  /// redraw contending with LC3 audio TX).
  bool _speechLayoutPinned = false;

  /// Conversing session: keep SpeechLayout (static rainbow + header dot)
  /// until capturing/idle. TTS only toggles wave motion (0x70), no blank HUD.
  bool _conversingRainbowHold = false;

  /// The image on the glass was sent with `overSpeech`: Noa's reply keeps
  /// it up (no speech layout / wave) until [releaseImageHold].
  bool _imageOverSpeech = false;

  /// The last image went to [HaloLayout.photoLayout]. Its clear stays on
  /// that layout: going through [HaloLayout.imageLayout] first would flash
  /// a black glass with only the battery ring before the next screen.
  bool _imageFullScreen = false;

  /// True when this speech run used OLED power_save instead of speech wave
  /// ([UserPrefs.haloTtsDisplayOff] A/B). Cleared in [stopSpeechWave].
  bool _ttsDisplayPowerSaveActive = false;

  /// Latest HUD chrome deferred while [_speechLayoutPinned]; flushed after TTS.
  HudChromeRequest? _deferredHud;

  /// When [_deferredHud] was parked — lets the TX-release replay keep only
  /// the newest of a deferred HUD and a deferred image.
  DateTime? _deferredHudAt;

  /// A layout write was skipped by the bus (Audio TX) — the cache was left
  /// unset so the replay re-sends it.
  bool _layoutReplayDue = false;

  /// Newest image / encounter sprite that could not go out while Audio TX
  /// owned GATT. Replayed once TX releases; dropped after [_imageReplayTtl],
  /// on any reset / clear, or when a newer image is sent.
  Future<void> Function()? _pendingImageReplay;

  DateTime? _pendingImageReplayAt;

  String? _pendingImageReplayLabel;

  /// Polls for Audio TX release after a skip; stops on release or deadline.
  Timer? _txReleaseReplayTimer;

  DateTime? _txReleaseReplayDeadline;

  /// Single-flight so hybrid transcript + agent-state + LiveKit listener
  /// cannot stack SET_LAYOUT / 0x70 on top of LC3 Audio TX.
  Future<void>? _armSpeechInFlight;

  /// Glass kind cache — SET_LAYOUT only when this (or its layout) changes.
  HaloDisplayKind? _currentKind;

  /// Idle chrome flags from callers (not watched from LiveKit).
  bool _idleShowListeningHint = true;

  bool _idleCapturingDot = true;

  /// Latest-wins HUD coalesce (skip superseded FIFO slots).
  final HaloHudCoalesce _hudCoalesce = HaloHudCoalesce();

  /// Wake-word card: the player's avatar, rasterized once with the circle
  /// mask, uploaded into Lua's avatar slot ([DeviceProtocolFlags
  /// .avatarCacheFlag]) so a trigger shows it with one packet while the mic
  /// streams. [_avatarCachedKey] is what the glasses hold right now; a BLE
  /// reconnect or an `AVC:none` from Lua drops it and the next idle moment
  /// re-fills the slot.
  TxSprite? _conversingAvatarSprite;

  String? _conversingAvatarKey;

  String? _avatarCachedKey;

  Future<void>? _avatarUploadInFlight;

  /// Any HUD or layout write after the card supersedes its timed hand-off to
  /// "Listening" (Thinking, Noa speaking, a new session, ...).
  int _conversingCardGen = 0;

  Timer? _conversingCardTimer;

  /// Idle avatar greeting ([showIdleAvatarGreeting]) on glass, then the
  /// capturing idle HUD comes back.
  Timer? _idleGreetingTimer;

  /// Incoming game invite card ([showGameInviteCard]) on glass.
  Timer? _gameInviteCardTimer;

  /// The hold starts on Lua's `AVC:shown`, so it is glass time: the chime
  /// streams over the same link right after the card and used to eat half
  /// of it. A late or lost ack arms the hold anyway after this wait.
  Timer? _conversingCardAckTimer;

  /// `AVC:shown` that landed before the wait was armed (the ack can beat the
  /// send future's continuation); consumed by [_awaitConversingCardShown].
  DateTime? _avatarCardShownAt;

  /// While >0, encounter intro ISB/TSB pipeline owns the Halo — block speech wave
  /// and other layout hijacks (e.g. bubble TTS during overlay).
  int _encounterCinematicHold = 0;

  // Implemented in this class or its other part mixins.
  HaloLayout get _imageClearLayout;
  bool _canSendToHaloDisplay();
  BrilliantDevice? _haloDisplayDevice();
  bool _expectsBleMicContention();
  bool _audioTxOwnsGatt();
  bool get _imageHeldOverSpeech;
  bool _allowsHeavyRaster();
  void _cancelDeferredCapturingHint({required String reason});
  Future<bool> _deferHeavyRasterIfBackground({
    required String reason,
    String? text,
    bool isImageOrEncounter = false,
  });
  Future<void> _ensureKind(
    HaloDisplayKind kind, {
    bool allowDuringSpeechPin = false,
    bool overSpeech = false,
  });
  Future<bool> _sendHudChromeImpl(
    HudChromeRequest req, {
    // ignore: unused_element_parameter
    bool deferOnSkip = true,
  });
  void _deferImageUntilTxRelease(String label, Future<void> Function() replay);
  void _dropPendingImageReplay(String reason);
  Future<bool> showWhenGlassFree(
    String label,
    Future<bool> Function() attempt, {
    bool Function()? waitWhile,
    bool Function()? stillWanted,
    bool heavyRaster = false,
    bool drawsOverConversation = false,
    bool overSpeech = false,
    Duration maxWait = const Duration(seconds: 20),
  });
  Future<void> _releaseImageHoldImpl();
  void _scheduleReplayAfterTxRelease(String reason);
  Future<void> _restoreIdleChrome();
  void _markImageOrEncounterVisible();
  Future<void> _applyTransactionPriority(DisplayTransactionPriority priority);
  Future<T> _enqueueDisplay<T>(
    String label,
    Future<T> Function() operation, {
    DisplayTransactionPriority priority = DisplayTransactionPriority.content,
  });
  bool isShowingCapturingIdleHint();
  void _notifyCapturingDisplayActivity();
  Future<void> _applyVisualState();
  // ignore: unused_element_parameter
  Future<void> _sendSpeechWave({bool? on, int? mode});
  void resetForNewSession();
  Future<void> _recoverImagePipeline({
    required BrilliantDevice device,
    required HaloDeviceBus bus,
    HaloLayout clearOnLayout = HaloLayout.imageLayout,
  });
  Future<void> activateSpeechLayout();
  // ignore: unused_element_parameter
  Future<void> _ensureConversingAvatarCached({bool allowBackground = false});
  Future<void> enterCapturingState({
    bool showListeningHint = true,
    bool capturingDot = false,
  });
  Future<void> _pushCapturingListeningHintOrDefer({required String reason});
  Future<void> restoreCapturingHintNonBlocking({String reason = ' '});
  Future<void> _setLayout(
    HaloLayout layout, {
    // ignore: unused_element_parameter
    bool allowDuringSpeechPin = false,
    bool overSpeech = false,
  });
  Future<void> sendPersistentText(String text);
  Future<void> _sendPersistentTextImpl(String text);
  void flushDeferredHud();
  Future<void> restoreAfterEncounterExit({required bool vasCapturingMode});
  Future<void> _clearEncounterSprites(BrilliantDevice device);
  Future<bool> _sendRasterizedImageImpl(
    Uint8List imageBytes, {
    bool deferOnSkip = true,
    bool overSpeech = false,
    bool inBackground = false,
    bool fullScreen = false,
    TxSprite? prepared,
  });
  Future<TxSprite> _spriteFromImageBytes(
    Uint8List imageBytes, {
    bool fullScreen = false,
  });
  Uint8List _applyCircleMask(Uint8List pixels);
  Future<bool> _sendRasterizedEncounterSpriteImpl(
    TxSprite sprite,
    String text, {
    // ignore: unused_element_parameter
    int width = 146,
    // ignore: unused_element_parameter
    int lineHeight = 20,
    // ignore: unused_element_parameter
    int fontSize = 16,
    // ignore: unused_element_parameter
    int maxDisplayLines = 3,
    // ignore: unused_element_parameter
    String fontFamily = AppFonts.pixel,
    bool deferOnSkip = true,
    bool inBackground = false,
  });
}
