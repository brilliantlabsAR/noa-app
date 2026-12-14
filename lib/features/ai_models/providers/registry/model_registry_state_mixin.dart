part of 'package:noa/features/ai_models/providers/model_registry_notifier.dart';

final _log = Logger('ModelRegistry');

// CRITICAL: QlipSdkPlugin.handleInitialize() creates a NEW ModelManager
// instance every time, wiping ALL previously registered models. We must
// call initialize() EXACTLY ONCE per successful session.
bool _sdkInitialized = false;

bool _sdkInitFailed = false;

/// Device-key setup failure; blocks [_ensureSdkInitialized] until its
/// `retryAt` (null: until the next launch).
DeviceKeyAuthException? _deviceKeyBlocked;

/// One initialize at a time: parallel model loads share it, so a first
/// launch registers the device key once.
Future<void>? _sdkInitInFlight;

/// Re-registration after a model start found the key revoked. Kept once it
/// succeeds, so each launch registers at most once from that path.
Future<void>? _deviceKeyRecovery;

const _whisperComponents = ['encoder'];

bool _isUnknownWhisperModelError(Object e) {
  final msg = e.toString().toLowerCase();
  return msg.contains('unknown model') && msg.contains('whisper');
}

const _vlmEngineComponents = ['vision_encoder', 'decoder'];

/// Android: development key unless Google Play installed the app (see
/// [TheStageDeviceKeyAuth.usesDevelopmentKey]). `null` on iOS, or when the
/// installer cannot be read: the SDK then picks production for a release
/// build.
Future<bool?> _androidDevelopmentKey() async {
  if (!Platform.isAndroid) {
    return null;
  }
  try {
    final installer = (await PackageInfo.fromPlatform()).installerStore;
    final development = TheStageDeviceKeyAuth.usesDevelopmentKey(installer);
    _log.info(
      'Device key: ${development ? 'development' : 'production'} '
      '(installer=$installer)',
    );
    return development;
  } catch (e) {
    _log.warning('Device key: installer unknown ($e) — SDK default');
    return null;
  }
}

/// SDK name of the NeuTTS voice earlier iOS builds installed (~264 MB).
const _retiredIosVoiceModel = 'neutts_engines';

/// SDK model type of the NeuTTS voice earlier Android builds staged.
const _retiredAndroidVoiceType = 'neutts';

/// Deletes the NeuTTS voice left by earlier builds: Noa now speaks with
/// Phonon / Pocket TTS, so nothing starts it again. No-op once it is gone.
Future<void> _removeRetiredNeuTts() async {
  try {
    if (Platform.isAndroid) {
      final freed = await QlipSdk.removeAndroidModel(
        modelType: _retiredAndroidVoiceType,
      );
      if (freed > 0) {
        _log.info(
          '[MODEL_UPDATE] $_retiredAndroidVoiceType: removed retired '
          'NeuTTS, freed $freed bytes',
        );
      }
      return;
    }
    final info = await QlipSdk.getModelInfo(_retiredIosVoiceModel);
    if (info == null) {
      return;
    }
    final result = await QlipSdk.removeModel(modelName: _retiredIosVoiceModel);
    _log.info(
      '[MODEL_UPDATE] $_retiredIosVoiceModel: removed retired NeuTTS '
      '(revision ${info['revision']}) removed=${result['removed']}',
    );
  } catch (e) {
    _log.warning('[MODEL_UPDATE] retired NeuTTS remove failed — $e');
  }
}

/// iOS 27+: Hugging Face only (AppleSDK 27bf355 advice). Older iOS keeps
/// `apple-first`; starts pass [IosAppleAssets] locations so the SDK tries
/// the Apple pack first and falls back to HF on its own.
Future<void> _selectIosEngineSource() async {
  try {
    final ios = await DeviceInfoPlugin().iosInfo;
    final major = int.tryParse(ios.systemVersion.split('.').first) ?? 0;
    IosAppleAssets.iosMajor = major;
    if (major >= 27) {
      QlipSdk.engineSource = 'hf';
    }
    // pinsMajor is the synchronous read behind IosHfRevisions; it must
    // agree with major or iOS 27 starts the base (non Core AI) pins.
    _log.info(
      '[sdk] iOS $major engineSource=${QlipSdk.engineSource} '
      'pinsMajor=${IosHfRevisions.iosMajor}',
    );
  } catch (e) {
    _log.warning(
      '[sdk] iOS version read failed, keeping '
      'engineSource=${QlipSdk.engineSource}: $e',
    );
  }
}

/// Re-check cadence while a model compiles (no stall timeout then).
const Duration _compilingPoll = Duration(seconds: 30);

/// Shared state for every [ModelRegistry] mixin (formerly the fields of
/// [ModelRegistry]). Behaviour mixins declare
/// `on _$ModelRegistry, _ModelRegistryStateMixin` so the fields resolve
/// without abstract redeclarations.
mixin _ModelRegistryStateMixin on _$ModelRegistry {
  // ── Cross-mixin methods (implemented by ModelRegistry and its mixins) ──
  // ModelRegistry
  Future<T> _withHexagonPrepareLock<T>(Future<T> Function() action);
  Future<void> _ensureSdkInitialized();
  bool _shouldSkipStopModelForBackground();
  Future<void> _startModelGuarded(
    ModelId id,
    ModelConfig config, {
    Map<String, dynamic>? startConfigOverride,
  });
  Future<void> ensureReady(ModelId id);
  int startGeneration(ModelId id);
  bool get usesAndroidResidentLayout;
  // _ModelRegistryWhisperMixin
  Future<bool> _restoreWhisperAfterFullStop();
  Future<bool> loadWhisperComponents();
  // _ModelRegistryVlmMixin
  Future<void> ensureVoiceModelsResident();
  // _ModelRegistryResetMixin
  Future<bool> recoverUnknownNativeModelIfNeeded(
    Object error, {
    ModelId? fallbackId,
    bool force = false,
  });
  Future<void> stopAndResetModel(
    ModelId id, {
    bool allowDuringSessionLoad = false,
  });
  // _ModelRegistryLoadMixin
  Future<void> _finalizeTtsLoad(String modelName);
  Future<void> _loadModel(ModelId id);
  // _ModelRegistryProgressMixin
  bool _isLikelyNativeStart(ModelId id);
  void _logLoadFailure(ModelId id, Object e, StackTrace st);
  void _onSdkProgress(Map<String, dynamic> event);
  void _updateStatus(ModelId id, ModelStatus status);
  String _userFacingLoadError(Object e);
  // _ModelRegistryStartMixin
  Future<void> _stopNativeModelBestEffort(String modelName);

  // One completer per model so concurrent callers to ensureReady all await the
  // same Future instead of spawning duplicate load operations.
  final Map<ModelId, Completer<void>> _completers = {};

  TheStageDeviceKeyAuth? _deviceKeyAuth;

  StreamSubscription<Map<String, dynamic>>? _progressSub;

  /// SDK name of the voice model last started. Phonon / Pocket TTS are one
  /// model per language (every iOS language, English on Android), so after
  /// the language setting changes the running model may no longer be the one
  /// [modelConfigs] names.
  String? _runningTtsModelName;

  /// Whisper encoder resident in CoreML memory (between load/unload swap).
  bool _isWhisperEncoderLoaded = false;

  Future<void>? _whisperLoadFuture;

  // Track the last reported progress percentage per model to throttle
  // Riverpod state updates. Without this, every 0.1% tick fires a full
  // state rebuild, saturating the event queue in debug mode.
  final Map<ModelId, int> _lastKnownPct = {};

  /// Debounce Play AI-pack confirmation UI for a single wait cycle.
  bool _aiPackConfirmDialogShown = false;

  /// Last download/compile progress event per model (stall watchdog).
  final Map<ModelId, DateTime> _lastProgressBeat = {};

  /// Last logged load-status key per model (phase + 5% download bucket), so
  /// per-64 KB download ticks don't flood the log.
  final Map<ModelId, String> _lastLoggedStatus = {};

  /// Last logged `[asset]` key per model name (source + phase).
  final Map<String, String> _lastLoggedAsset = {};

  /// Android: already retried this model from Hugging Face after an AI-pack stall.
  final Set<ModelId> _hfFallbackUsed = {};

  /// iOS: engine files are on disk (`[asset] phase=prepared`) for the current
  /// start, so only local load/compile is left (no stall timeout then).
  final Set<ModelId> _enginesPrepared = {};

  /// Play fetch parked on confirmation / Wi-Fi — stall faster and fall back.
  final Set<ModelId> _aiPackParked = {};

  /// Apple Background Assets waiting for network — do not stall-timeout.
  final Set<ModelId> _baNetworkParked = {};

  final Map<ModelId, Future<bool>> _unknownNativeRecoverInFlight = {};

  /// Prevents VAD/WW (~32ms) from stop/start looping the same slot.
  final Map<ModelId, DateTime> _unknownNativeRecoverCooldownUntil = {};

  final Map<ModelId, int> _startGenerations = {};

  Future<void>? _hexagonPrepareTail;

  /// Android: Whisper was [QlipSdk.stopModel]'d for VLM — [prepareModel] alone
  /// cannot revive it; next STT/listen must [ensureReady] (full startModel).
  /// Mirrors Stage iOS vlm_voice_assistant restore, but Android has no component
  /// unload path that frees Hexagon for VLM without a full stop.
  bool _whisperNeedsFullStart = false;

  /// Matches Stage voice_assistant / vlm_voice_assistant `_warmedUp`: ANE/NPU
  /// inferStream prime once per process even across stopModel/startModel.
  /// Kept per model: on iOS each language has its own voice model.
  final Set<String> _ttsWarmedModels = {};

  Future<bool>? _whisperFullRestoreFuture;
  Future<void>? _audioModelsRestartFuture;

  /// True when the VLM model slot is registered but its engines are unloaded.
  bool _vlmEnginesParked = false;
}
