import 'dart:async';
import 'dart:convert';

import 'package:noa/core/constants/aec_constants.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/constants/halo_hud_font.dart';
import 'package:noa/core/constants/noa_env_constants.dart';
import 'package:noa/core/constants/standby_config.dart';
import 'package:noa/core/constants/tts_speed_constants.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/core/utils/audio_route_device_mode.dart';
import 'package:noa/core/utils/vlm_pipeline_tier.dart';
import 'package:noa/features/ai_models/models/pipeline_config.dart';
import 'package:noa/models/device_history.dart';
import 'package:noa/models/transcription_log.dart';

enum TuneLength {
  shortest('shortest'),
  short('short'),
  standard('standard'),
  long('long'),
  longest('longest');

  const TuneLength(this.value);
  final String value;
}

class UserPrefs {
  static final UserPrefs _instance = UserPrefs._internal();
  AppStorage? _storage;

  factory UserPrefs() => _instance;

  UserPrefs._internal();

  Future<void> init() async {
    await AppStorage.init();
    _storage = AppStorage.instance;
  }

  AppStorage get prefs {
    if (_storage == null) {
      throw Exception('UserPrefs not initialized. Call init() first.');
    }
    return _storage!;
  }

  // Getters
  String get tunePrompt =>
      prefs.getString(_tunePromptKey) ??
      "You are Noa, a smart and witty personal AI assistant inside the user's AR smart glasses that answers all user queries and questions";

  int get tuneTemperature => prefs.getInt(_tuneTemperatureKey) ?? 50;

  int get tuneLength => prefs.getInt(_tuneLengthKey) ?? 3;

  bool get textToSpeech => prefs.getBool(_textToSpeechKey) ?? true;

  String get apiEndpoint => prefs.getString(_apiEndpointKey) ?? '';

  String get apiToken => prefs.getString(_apiTokenKey) ?? '';

  String get apiHeader => prefs.getString(_apiHeaderKey) ?? '';

  bool get customServer => prefs.getBool(_customServerKey) ?? false;

  bool get promptless => prefs.getBool(_promptlessKey) ?? false;

  String get pairedDevice => prefs.getString(_pairedDevice) ?? '';

  String get livekitToken => prefs.getString(_livekitToken) ?? '';
  String get languageCode => prefs.getString(_languageCodeKey) ?? '';
  String get voice => prefs.getString(_voiceKey) ?? '';
  String get audioOutputRoute =>
      prefs.getString(_audioOutputRouteKey) ??
      AudioRouteDeviceMode.defaultRoute;

  // Keys — all values sourced from StorageKeys
  static const String _tunePromptKey = StorageKeys.tunePrompt;
  static const String _tuneTemperatureKey = StorageKeys.tuneTemperature;
  static const String _tuneLengthKey = StorageKeys.tuneLength;
  static const String _textToSpeechKey = StorageKeys.textToSpeech;
  static const String _apiEndpointKey = StorageKeys.apiEndpoint;
  static const String _apiTokenKey = StorageKeys.apiToken;
  static const String _apiHeaderKey = StorageKeys.apiHeader;
  static const String _customServerKey = StorageKeys.customServer;
  static const String _promptlessKey = StorageKeys.promptless;
  static const String _pairedDevice = StorageKeys.pairedDevice;
  static const String _livekitToken = StorageKeys.livekitToken;
  static const String _userAcceptedTerms = StorageKeys.userAcceptedTerms;
  static const String _languageCodeKey = StorageKeys.languageCode;
  static const String _voiceKey = StorageKeys.voice;
  static const String _audioOutputRouteKey = StorageKeys.audioOutputRoute;
  static const String _photosEnabledKey = StorageKeys.photosEnabled;
  static const String _photoIntervalSecondsKey =
      StorageKeys.photoIntervalSeconds;
  static const String _hasCompletedOnboarding =
      StorageKeys.hasCompletedOnboarding;
  static const String _connectedDevicesHistory =
      StorageKeys.connectedDevicesHistory;
  static const String _deviceNicknames = StorageKeys.deviceNicknames;
  static const String _lastConnectedDevice = StorageKeys.lastConnectedDevice;
  static const String _deviceDisconnectPrefix =
      StorageKeys.deviceDisconnectPrefix;
  static const String _autoReconnectPrefix = StorageKeys.autoReconnectPrefix;
  static const String _globalAutoReconnectKey = StorageKeys.globalAutoReconnect;
  static const String _vasModeOverrideKey = StorageKeys.vasModeOverride;
  static const String _onDeviceTtsLanguageKey = StorageKeys.onDeviceTtsLanguage;
  static const String _onDeviceTtsSpeedKey = StorageKeys.onDeviceTtsSpeed;
  static const String _turnPatienceLevelKey = StorageKeys.turnPatienceLevel;
  static const String _vlmEncodingEnabledKey = StorageKeys.vlmEncodingEnabled;
  static const String _vlmSceneGateEnabledKey = StorageKeys.vlmSceneGateEnabled;
  static const String _vlmSceneChangeThresholdKey =
      StorageKeys.vlmSceneChangeThreshold;
  static const String _vlmCaptionEmbeddingEnabledKey =
      StorageKeys.vlmCaptionEmbeddingEnabled;
  static const String _vlmPipelineTierKey = StorageKeys.vlmPipelineTier;
  static const String _vlmEmbeddingUploadEnabledKey =
      StorageKeys.vlmEmbeddingUploadEnabled;
  static const String _glasslessModeKey = StorageKeys.glasslessMode;
  static const String _haloFirmwareCheckBypassKey =
      StorageKeys.haloFirmwareCheckBypass;
  static const String _haloTtsDisplayOffKey = StorageKeys.haloTtsDisplayOff;
  static const String _haloHudFontSizeKey = StorageKeys.haloHudFontSize;
  static const String _haloConversationCaptionsKey =
      StorageKeys.haloConversationCaptions;
  static const String _haloTtsGain12Key = StorageKeys.haloTtsGain12;
  static const String _haloTtsMakeupGainDbKey = StorageKeys.haloTtsMakeupGainDb;
  static const String _haloTtsCaptureLastReplyKey =
      StorageKeys.haloTtsCaptureLastReply;
  static const String _capturedSpeechNlpKey = StorageKeys.capturedSpeechNlp;
  static const String _capturedSpeechNlpModeKey =
      StorageKeys.capturedSpeechNlpMode;

  // LiveKit transcription session keys
  static const String _lkSessionIdsKey = StorageKeys.lkSessionIds;
  static const String _lkSessionPrefix = StorageKeys.lkSessionPrefix;
  static const String _lkLastTabKey = StorageKeys.lkLastTab;
  static const String _lkLastSessionKey = StorageKeys.lkLastSession;
  static const String _profileUserId = StorageKeys.profileUserId;
  static const String _cachedUserIdKey = StorageKeys.cachedUserId;
  static const String _realtimeInterruptionKey =
      StorageKeys.realtimeInterruption;
  static const String _aecModeKey = StorageKeys.aecMode;
  static const String _releaseLogCaptureKey = StorageKeys.releaseLogCapture;
  static const String _phoneVoiceEngineEnabledKey =
      StorageKeys.phoneVoiceEngineEnabled;
  static const String _developerModeUnlockedKey =
      StorageKeys.developerModeUnlocked;
  static const String _speakerLabDebugEnabledKey =
      StorageKeys.speakerLabDebugEnabled;
  static const String _notesDiarizationLiveKey =
      StorageKeys.notesDiarizationLive;
  static const String _notesLivePreviewKey = StorageKeys.notesLivePreview;
  static const String _vasMicAnalyzerRecordingKey =
      StorageKeys.vasMicAnalyzerRecordingEnabled;
  static const String _vasMicPipelineMonitorKey =
      StorageKeys.vasMicPipelineMonitorEnabled;
  static const String _standbySilenceTimeoutSecKey =
      StorageKeys.standbySilenceTimeoutSec;
  static const String _standbyListenOnWakeKey = StorageKeys.standbyListenOnWake;
  static const String _permissionConsentSheetCompletedKey =
      StorageKeys.permissionConsentSheetCompleted;
  static const String _cloudAiConsentAcceptedKey =
      StorageKeys.cloudAiConsentAccepted;
  static const String _welcomeIntroSeenKey = StorageKeys.welcomeIntroSeen;
  static const String _permissionConsentNotificationsOptInKey =
      StorageKeys.permissionConsentNotificationsOptIn;
  static const String _permissionConsentBluetoothOptInKey =
      StorageKeys.permissionConsentBluetoothOptIn;
  static const String _permissionConsentMicrophoneOptInKey =
      StorageKeys.permissionConsentMicrophoneOptIn;
  static const String _permissionConsentLocationOptInKey =
      StorageKeys.permissionConsentLocationOptIn;
  // Unified user prefs blob (deep-merge tree)
  static const String _userPrefsBlob = StorageKeys.userPrefsBlob;

  // Setters
  Future<void> saveLanguageCode(String code) async {
    await prefs.setString(_languageCodeKey, code);
  }

  Future<void> saveVoice(String voice) async {
    await prefs.setString(_voiceKey, voice);
  }

  Future<void> saveAudioOutputRoute(String value) async =>
      await prefs.setString(_audioOutputRouteKey, value);

  // Image streaming on by default. Live photo cadence is capturing 60s /
  // conversing 30s for all devices (see LiveKitConfig).
  bool get photosEnabledPref => prefs.getBool(_photosEnabledKey) ?? true;

  Future<void> savePhotosEnabled(bool value) async =>
      await prefs.setBool(_photosEnabledKey, value);

  Future<void> saveTunePrompt(String value) async =>
      await prefs.setString(_tunePromptKey, value);

  Future<void> saveTuneTemperature(int value) async =>
      await prefs.setInt(_tuneTemperatureKey, value);

  Future<void> saveTuneLength(int value) async =>
      await prefs.setInt(_tuneLengthKey, value);

  Future<void> saveTextToSpeech(bool value) async =>
      await prefs.setBool(_textToSpeechKey, value);

  Future<void> saveApiEndpoint(String value) async =>
      await prefs.setString(_apiEndpointKey, value);

  Future<void> saveApiToken(String value) async =>
      await prefs.setString(_apiTokenKey, value);

  Future<void> saveApiHeader(String value) async =>
      await prefs.setString(_apiHeaderKey, value);

  Future<void> saveCustomServer(bool value) async =>
      await prefs.setBool(_customServerKey, value);

  Future<void> savePromptless(bool value) async =>
      await prefs.setBool(_promptlessKey, value);

  Future<void> savePairedDevice(String value) async {
    await prefs.setString(_pairedDevice, value);
  }

  Future<void> removePairedDevice() async {
    await prefs.delete(_pairedDevice);
  }

  /// Deletes credentials older builds kept in (unencrypted) MMKV: both copies
  /// of the custom server token/header and the LiveKit token.
  Future<void> deleteLegacyTokenCopies() async {
    for (final key in [
      _apiTokenKey,
      _apiHeaderKey,
      _livekitToken,
      StorageKeys.userApiToken,
      StorageKeys.userApiHeader,
    ]) {
      if (prefs.containsKey(key)) {
        await prefs.delete(key);
      }
    }
  }

  Future<void> saveLivekitToken(String value) async =>
      await prefs.setString(_livekitToken, value);

  Future<String?> getPairedDevice() async {
    return prefs.getString(_pairedDevice);
  }

  Future<void> saveUserAcceptedTerms(bool value) async =>
      await prefs.setBool(_userAcceptedTerms, value);

  Future<bool> getUserAcceptedTerms() async {
    return prefs.getBool(_userAcceptedTerms) ?? false;
  }

  Future<void> saveHasCompletedOnboarding(bool value) async =>
      await prefs.setBool(_hasCompletedOnboarding, value);

  Future<bool> getHasCompletedOnboarding() async {
    return prefs.getBool(_hasCompletedOnboarding) ?? false;
  }

  // Device History Methods
  Future<List<DeviceHistory>> getDeviceHistory() async {
    final jsonString = prefs.getString(_connectedDevicesHistory);
    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = json.decode(jsonString);
      return jsonList.map((json) => DeviceHistory.fromJson(json)).toList();
    } catch (e) {
      // If there's an error parsing, return empty list
      return [];
    }
  }

  Future<void> saveDeviceHistory(List<DeviceHistory> devices) async {
    final jsonList = devices.map((device) => device.toJson()).toList();
    await prefs.setString(_connectedDevicesHistory, json.encode(jsonList));
  }

  Future<void> addOrUpdateDevice(DeviceHistory device) async {
    final devices = await getDeviceHistory();

    // Remove existing device with same ID if it exists
    devices.removeWhere(
      (d) => d.id == device.id || d.macAddress == device.macAddress,
    );

    // Add the new/updated device at the beginning
    devices.insert(0, device);

    // Keep only the last 10 devices
    if (devices.length > 10) {
      devices.removeRange(10, devices.length);
    }

    await saveDeviceHistory(devices);
  }

  Future<void> removeDevice(String deviceId) async {
    final devices = await getDeviceHistory();
    devices.removeWhere((d) => d.id == deviceId);
    await saveDeviceHistory(devices);
  }

  Future<void> clearDeviceHistory() async {
    await prefs.delete(_connectedDevicesHistory);
  }

  // Device nickname management
  Future<Map<String, String>> getDeviceNicknames() async {
    // Prefer unified blob if present
    final blob = prefs.getString(_userPrefsBlob);
    if (blob != null && blob.isNotEmpty) {
      try {
        final Map<String, dynamic> root = json.decode(blob);
        final Map<String, dynamic> bt =
            (root['bluetooth'] as Map?)?.cast<String, dynamic>() ?? {};
        final Map<String, dynamic> dn =
            (bt['deviceNicknames'] as Map?)?.cast<String, dynamic>() ?? {};
        return dn.map((k, v) => MapEntry(k, v?.toString() ?? ''));
      } catch (_) {}
    }
    // Fallback: legacy flat storage
    final jsonStr = prefs.getString(_deviceNicknames);
    if (jsonStr == null || jsonStr.isEmpty) return {};
    try {
      final Map<String, dynamic> decoded = json.decode(jsonStr);
      return Map<String, String>.from(decoded);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveDeviceNickname(String macAddress, String nickname) async {
    // Update unified blob (preferred)
    try {
      final raw = prefs.getString(_userPrefsBlob);
      Map<String, dynamic> root = {};
      if (raw != null && raw.isNotEmpty) {
        try {
          root = json.decode(raw) as Map<String, dynamic>;
        } catch (_) {}
      }
      root['bluetooth'] =
          (root['bluetooth'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{};
      final bt = root['bluetooth'] as Map<String, dynamic>;
      bt['deviceNicknames'] =
          (bt['deviceNicknames'] as Map?)?.cast<String, dynamic>() ??
          <String, dynamic>{};
      final dn = bt['deviceNicknames'] as Map<String, dynamic>;
      if (nickname.isEmpty) {
        dn.remove(macAddress);
      } else {
        dn[macAddress] = nickname;
      }
      await prefs.setString(_userPrefsBlob, json.encode(root));
    } catch (_) {}

    // Maintain legacy flat storage for backward-compat consumers
    try {
      final nicknames = await getDeviceNicknames();
      if (nickname.isEmpty) {
        nicknames.remove(macAddress);
      } else {
        nicknames[macAddress] = nickname;
      }
      await prefs.setString(_deviceNicknames, json.encode(nicknames));
    } catch (_) {}
  }

  Future<void> removeDeviceNickname(String macAddress) async {
    await saveDeviceNickname(macAddress, '');
  }

  Future<void> clearDeviceNicknames() async {
    // Clear both blob and legacy
    try {
      final raw = prefs.getString(_userPrefsBlob);
      if (raw != null && raw.isNotEmpty) {
        final Map<String, dynamic> root = json.decode(raw);
        if (root['bluetooth'] is Map) {
          (root['bluetooth'] as Map)['deviceNicknames'] = <String, dynamic>{};
          await prefs.setString(_userPrefsBlob, json.encode(root));
        }
      }
    } catch (_) {}
    await prefs.delete(_deviceNicknames);
  }

  // Last connected device management
  Future<void> saveLastConnectedDevice(String deviceId) async {
    await prefs.setString(_lastConnectedDevice, deviceId);
  }

  Future<String?> getLastConnectedDevice() async {
    return prefs.getString(_lastConnectedDevice);
  }

  Future<void> clearLastConnectedDevice() async {
    await prefs.delete(_lastConnectedDevice);
  }

  // Device disconnect state management
  Future<void> saveDeviceDisconnectState(
    String deviceId,
    bool wasUserInitiated,
  ) async {
    final key = '$_deviceDisconnectPrefix$deviceId';
    await prefs.setBool(key, wasUserInitiated);
  }

  Future<bool?> getDeviceDisconnectState(String deviceId) async {
    final key = '$_deviceDisconnectPrefix$deviceId';
    return prefs.getBool(key);
  }

  Future<void> clearDeviceDisconnectState(String deviceId) async {
    final key = '$_deviceDisconnectPrefix$deviceId';
    await prefs.delete(key);
  }

  // Global auto-reconnect setting
  Future<bool> getGlobalAutoReconnectEnabled() async {
    return prefs.getBool(_globalAutoReconnectKey) ?? true; // Default ON
  }

  Future<void> setGlobalAutoReconnectEnabled(bool enabled) async {
    await prefs.setBool(_globalAutoReconnectKey, enabled);
  }

  /// Dev-tools voice pipeline override name (`VasModeOverride.name`).
  /// Defaults to `auto` (hardware resolution).
  String get vasModeOverride => prefs.getString(_vasModeOverrideKey) ?? 'auto';

  Future<void> saveVasModeOverride(String name) async =>
      await prefs.setString(_vasModeOverrideKey, name);

  /// On-device voice language token (`english`, `french`, …).
  String get onDeviceTtsLanguage =>
      prefs.getString(_onDeviceTtsLanguageKey) ?? PipelineConfig.ttsLanguage;

  Future<void> saveOnDeviceTtsLanguage(String token) async =>
      await prefs.setString(_onDeviceTtsLanguageKey, token);

  /// On-device speech speed. Unset (new installs and updates) = 1.2x.
  double get onDeviceTtsSpeed => TtsSpeedConstants.clamp(
    prefs.getDouble(_onDeviceTtsSpeedKey) ?? TtsSpeedConstants.defaultSpeed,
  );

  Future<void> saveOnDeviceTtsSpeed(double speed) async => await prefs
      .setDouble(_onDeviceTtsSpeedKey, TtsSpeedConstants.clamp(speed));

  // VLM vision tier — default caption + CLIP + Gemma.
  VlmPipelineTier get vlmPipelineTier {
    final stored = prefs.getString(_vlmPipelineTierKey);
    if (stored != null) {
      return VlmPipelineTierX.fromStorage(stored);
    }
    // One-time migration from legacy booleans.
    final legacyEncoding = prefs.getBool(_vlmEncodingEnabledKey);
    if (legacyEncoding == false) {
      return VlmPipelineTier.rawOnly;
    }
    if (legacyEncoding == true) {
      if (prefs.getBool(_vlmCaptionEmbeddingEnabledKey) == true) {
        return VlmPipelineTier.captionClipGemma;
      }
      return VlmPipelineTier.captionClip;
    }
    return VlmPipelineTier.captionClipGemma;
  }

  Future<void> saveVlmPipelineTier(VlmPipelineTier tier) async {
    await prefs.setString(_vlmPipelineTierKey, tier.name);
    await _syncLegacyVlmPrefsFromTier(tier);
  }

  Future<void> _syncLegacyVlmPrefsFromTier(VlmPipelineTier tier) async {
    switch (tier) {
      case VlmPipelineTier.rawOnly:
        await prefs.setBool(_vlmEncodingEnabledKey, false);
        await prefs.setBool(_vlmSceneGateEnabledKey, false);
        await prefs.setBool(_vlmCaptionEmbeddingEnabledKey, false);
        await prefs.setBool(_vlmEmbeddingUploadEnabledKey, false);
      case VlmPipelineTier.captionClip:
        await prefs.setBool(_vlmEncodingEnabledKey, true);
        await prefs.setBool(_vlmSceneGateEnabledKey, true);
        await prefs.setBool(_vlmCaptionEmbeddingEnabledKey, false);
        await prefs.setBool(_vlmEmbeddingUploadEnabledKey, false);
      case VlmPipelineTier.captionClipGemma:
        await prefs.setBool(_vlmEncodingEnabledKey, true);
        await prefs.setBool(_vlmSceneGateEnabledKey, true);
        await prefs.setBool(_vlmCaptionEmbeddingEnabledKey, true);
        await prefs.setBool(_vlmEmbeddingUploadEnabledKey, true);
    }
  }

  /// Pipeline B on/off — derived from [vlmPipelineTier].
  bool get vlmEncodingEnabled => vlmPipelineTier.needsVlm;

  Future<void> saveVlmEncodingEnabled(bool value) async {
    if (value) {
      await saveVlmPipelineTier(
        vlmCaptionEmbeddingEnabled
            ? VlmPipelineTier.captionClipGemma
            : VlmPipelineTier.captionClip,
      );
    } else {
      await saveVlmPipelineTier(VlmPipelineTier.rawOnly);
    }
  }

  bool get vlmSceneGateEnabled => vlmPipelineTier.needsImageEmbedding;

  Future<void> saveVlmSceneGateEnabled(bool value) async {
    if (!value) {
      await saveVlmPipelineTier(VlmPipelineTier.rawOnly);
      return;
    }
    await saveVlmPipelineTier(
      vlmCaptionEmbeddingEnabled
          ? VlmPipelineTier.captionClipGemma
          : VlmPipelineTier.captionClip,
    );
  }

  double get vlmSceneChangeThreshold =>
      prefs.getDouble(_vlmSceneChangeThresholdKey) ??
      PipelineConfig.vlmSceneChangeThreshold;

  Future<void> saveVlmSceneChangeThreshold(double value) async =>
      await prefs.setDouble(_vlmSceneChangeThresholdKey, value);

  bool get vlmCaptionEmbeddingEnabled => vlmPipelineTier.needsTextEmbedding;

  Future<void> saveVlmCaptionEmbeddingEnabled(bool value) async {
    if (!value) {
      await saveVlmPipelineTier(
        vlmEncodingEnabled
            ? VlmPipelineTier.captionClip
            : VlmPipelineTier.rawOnly,
      );
      return;
    }
    await saveVlmPipelineTier(VlmPipelineTier.captionClipGemma);
  }

  bool get vlmEmbeddingUploadEnabled {
    if (vlmPipelineTier == VlmPipelineTier.captionClipGemma) {
      return true;
    }
    return prefs.getBool(_vlmEmbeddingUploadEnabledKey) ??
        PipelineConfig.vlmEmbeddingUploadEnabled;
  }

  Future<void> saveVlmEmbeddingUploadEnabled(bool value) async =>
      await prefs.setBool(_vlmEmbeddingUploadEnabledKey, value);

  /// True when capture start should warm the scene-gate models (CLIP, and
  /// Gemma when embedding is wanted) and capture stop should unload them.
  /// Not a debug switch — it is on for every tier except raw-only.
  bool get sceneGateModelsWarmOnCapture =>
      vlmPipelineTier != VlmPipelineTier.rawOnly || vlmEmbeddingUploadEnabled;

  // Real-time interruption via VAD (VAS-only developer toggle)
  bool get realtimeInterruptionEnabled =>
      prefs.getBool(_realtimeInterruptionKey) ??
      AecConstants.defaultRealtimeInterruptionEnabled;

  Future<void> saveRealtimeInterruptionEnabled(bool value) async =>
      await prefs.setBool(_realtimeInterruptionKey, value);

  /// Dev Tools: keep logs in a release / TestFlight build so a tester run can
  /// be read back. On by default in `dev`-flavour builds (testers), off in
  /// `prod` (store) builds.
  bool get releaseLogCaptureEnabled =>
      prefs.getBool(_releaseLogCaptureKey) ??
      releaseLogCaptureDefaultFor(NoaEnvConstants.flavor);

  /// Release log capture default for a build [flavor]: only `dev` captures
  /// without a tester turning it on.
  static bool releaseLogCaptureDefaultFor(String flavor) => flavor == 'dev';

  Future<void> saveReleaseLogCaptureEnabled(bool value) async =>
      await prefs.setBool(_releaseLogCaptureKey, value);

  AecMode get aecMode {
    final raw = prefs.getString(_aecModeKey);
    if (raw == null) {
      return AecConstants.defaultAecModeForPlatform();
    }
    return AecMode.fromNative(raw);
  }

  Future<void> saveAecMode(AecMode mode) async =>
      await prefs.setString(_aecModeKey, mode.nativeValue);

  /// iOS phone mic: shared voice-processing engine (true) or `record` (false).
  /// Default off: `record` with platform AEC is the +74 path. The engine made
  /// Apple voice processing suppress the user's voice under loud TTS.
  bool get phoneVoiceEngineEnabled =>
      prefs.getBool(_phoneVoiceEngineEnabledKey) ?? false;

  Future<void> savePhoneVoiceEngineEnabled(bool value) async =>
      await prefs.setBool(_phoneVoiceEngineEnabledKey, value);

  /// Dev Tools speaker-id probe. Default off — production
  /// paths must not trace or run extra infers when this is false.
  bool get speakerLabDebugEnabled =>
      prefs.getBool(_speakerLabDebugEnabledKey) ?? false;

  Future<void> saveSpeakerLabDebugEnabled(bool value) async =>
      await prefs.setBool(_speakerLabDebugEnabledKey, value);

  /// Memory notes: Nemotron live stream (true, default — the SDK
  /// example's live mode: turns land after each pause) or offline per
  /// finished clip (false: the clip's own Whisper stream paints words live,
  /// Nemotron labels the clip after it). Read at each note start.
  bool get notesDiarizationLive =>
      prefs.getBool(_notesDiarizationLiveKey) ?? true;

  Future<void> saveNotesDiarizationLive(bool value) async =>
      await prefs.setBool(_notesDiarizationLiveKey, value);

  /// Live notes: Whisper preview of the words as they are spoken (true,
  /// default). Off: text only when Nemotron commits the utterance. The
  /// preview shares Whisper with the pipeline's per-turn ASR; the per-turn
  /// log lines show whether a turn came back without text.
  bool get notesLivePreview => prefs.getBool(_notesLivePreviewKey) ?? true;

  Future<void> saveNotesLivePreview(bool value) async =>
      await prefs.setBool(_notesLivePreviewKey, value);

  /// Buffer mic PCM during TTS for Developer Tools WAV export (off by default).
  bool get vasMicAnalyzerRecordingEnabled =>
      prefs.getBool(_vasMicAnalyzerRecordingKey) ?? false;

  Future<void> saveVasMicAnalyzerRecordingEnabled(bool value) async =>
      await prefs.setBool(_vasMicAnalyzerRecordingKey, value);

  /// Live mic level/VAD/WW monitor in Developer Tools (off by default).
  bool get vasMicPipelineMonitorEnabled =>
      prefs.getBool(_vasMicPipelineMonitorKey) ?? false;

  Future<void> saveVasMicPipelineMonitorEnabled(bool value) async =>
      await prefs.setBool(_vasMicPipelineMonitorKey, value);

  int get standbySilenceTimeoutSec =>
      prefs.getInt(_standbySilenceTimeoutSecKey) ??
      StandbyConfig.defaultSilenceTimeoutSec;

  Future<void> saveStandbySilenceTimeoutSec(int seconds) async =>
      await prefs.setInt(_standbySilenceTimeoutSecKey, seconds);

  /// Developer Tools "Turn patience" level. Unset = 1, the shipped Smart Turn
  /// timing; callers clamp to the supported range.
  int get turnPatienceLevel => prefs.getInt(_turnPatienceLevelKey) ?? 1;

  Future<void> saveTurnPatienceLevel(int level) async =>
      await prefs.setInt(_turnPatienceLevelKey, level);

  bool get standbyListenOnWake =>
      prefs.getBool(_standbyListenOnWakeKey) ??
      StandbyConfig.defaultListenOnWake;

  Future<void> saveStandbyListenOnWake(bool value) async =>
      await prefs.setBool(_standbyListenOnWakeKey, value);

  /// Developer Mode: unlocked via secret gesture in release builds.
  bool get developerModeUnlocked =>
      prefs.getBool(_developerModeUnlockedKey) ?? false;

  Future<void> saveDeveloperModeUnlocked(bool value) async =>
      await prefs.setBool(_developerModeUnlockedKey, value);

  /// Puts every setting only Dev Tools can change back to its default and
  /// drops the unlock. For builds where Dev Tools cannot be opened, so an
  /// older build's choices (e.g. vision off) do not stick with no way back.
  Future<void> resetDeveloperToolsSettings() async {
    await saveVlmPipelineTier(VlmPipelineTier.captionClipGemma);
    for (final key in [
      _vasModeOverrideKey,
      _turnPatienceLevelKey,
      _haloTtsMakeupGainDbKey,
      _haloTtsCaptureLastReplyKey,
      _capturedSpeechNlpKey,
      _capturedSpeechNlpModeKey,
      _phoneVoiceEngineEnabledKey,
      _speakerLabDebugEnabledKey,
      _standbySilenceTimeoutSecKey,
      _standbyListenOnWakeKey,
      _haloFirmwareCheckBypassKey,
      _developerModeUnlockedKey,
    ]) {
      await prefs.delete(key);
    }
  }

  /// DevTools: when true, Halo connect skips forced OTA on FW mismatch.
  bool get haloFirmwareCheckBypass =>
      prefs.getBool(_haloFirmwareCheckBypassKey) ?? false;

  Future<void> saveHaloFirmwareCheckBypass(bool value) async =>
      await prefs.setBool(_haloFirmwareCheckBypassKey, value);

  /// On-glass HUD text size (8–16). Default [HaloHudFont.defaultSize].
  int get haloHudFontSize {
    final stored = prefs.getInt(_haloHudFontSizeKey);
    return HaloHudFont.clamp(stored ?? HaloHudFont.defaultSize);
  }

  Future<void> saveHaloHudFontSize(int size) async =>
      await prefs.setInt(_haloHudFontSizeKey, HaloHudFont.clamp(size));

  /// Show my words on Halo while I talk to Noa (on by default).
  bool get haloConversationCaptions =>
      prefs.getBool(_haloConversationCaptionsKey) ?? true;

  Future<void> saveHaloConversationCaptions(bool value) async =>
      await prefs.setBool(_haloConversationCaptionsKey, value);

  /// Dev Tools: OLED power_save during TTS; also dials speaker budget to 90.
  bool get haloTtsDisplayOff => prefs.getBool(_haloTtsDisplayOffKey) ?? false;

  Future<void> saveHaloTtsDisplayOff(bool value) async =>
      await prefs.setBool(_haloTtsDisplayOffKey, value);

  /// Dev Tools: when true, speaker.start uses gain=12 (max-headroom A/B).
  bool get haloTtsGain12 => prefs.getBool(_haloTtsGain12Key) ?? false;

  Future<void> saveHaloTtsGain12(bool value) async =>
      await prefs.setBool(_haloTtsGain12Key, value);

  double get haloTtsMakeupGainDb {
    final v = prefs.getDouble(_haloTtsMakeupGainDbKey);
    if (v == null) {
      return 15.0;
    }
    return v.clamp(0.0, 24.0);
  }

  Future<void> saveHaloTtsMakeupGainDb(double value) async =>
      await prefs.setDouble(_haloTtsMakeupGainDbKey, value.clamp(0.0, 24.0));

  /// Dev Tools: save the last Halo TTS reply as a WAV (first-word check).
  bool get haloTtsCaptureLastReply =>
      prefs.getBool(_haloTtsCaptureLastReplyKey) ?? false;

  Future<void> saveHaloTtsCaptureLastReply(bool value) async =>
      await prefs.setBool(_haloTtsCaptureLastReplyKey, value);

  /// Dev Tools: GLiNEREL mode token (`off` / `immediate` / `later`). Nothing
  /// picked yet reads as `later` (the default where GLiNEREL ships). A build that only
  /// saved the on/off switch keeps that choice: on is `immediate`, off `off`.
  String get capturedSpeechNlpModeToken {
    final saved = prefs.getString(_capturedSpeechNlpModeKey);
    if (saved != null && saved.isNotEmpty) {
      return saved;
    }
    final oldSwitch = prefs.getBool(_capturedSpeechNlpKey);
    if (oldSwitch == null) {
      return 'later';
    }
    return oldSwitch ? 'immediate' : 'off';
  }

  Future<void> saveCapturedSpeechNlpModeToken(String token) async =>
      await prefs.setString(_capturedSpeechNlpModeKey, token);

  bool get permissionConsentSheetCompleted =>
      prefs.getBool(_permissionConsentSheetCompletedKey) ?? false;

  bool get cloudAiConsentAccepted =>
      prefs.getBool(_cloudAiConsentAcceptedKey) ?? false;

  Future<void> saveCloudAiConsentAccepted(bool value) async =>
      await prefs.setBool(_cloudAiConsentAcceptedKey, value);

  bool get welcomeIntroSeen => prefs.getBool(_welcomeIntroSeenKey) ?? false;

  Future<void> saveWelcomeIntroSeen(bool value) async =>
      await prefs.setBool(_welcomeIntroSeenKey, value);

  Future<void> savePermissionConsentSheetCompleted(bool value) async =>
      await prefs.setBool(_permissionConsentSheetCompletedKey, value);

  bool permissionConsentOptIn(String storageKey) =>
      prefs.getBool(storageKey) ?? true;

  bool get permissionConsentNotificationsOptIn =>
      permissionConsentOptIn(_permissionConsentNotificationsOptInKey);

  bool get permissionConsentBluetoothOptIn =>
      permissionConsentOptIn(_permissionConsentBluetoothOptInKey);

  bool get permissionConsentMicrophoneOptIn =>
      permissionConsentOptIn(_permissionConsentMicrophoneOptInKey);

  bool get permissionConsentLocationOptIn =>
      permissionConsentOptIn(_permissionConsentLocationOptInKey);

  Future<void> savePermissionConsentNotificationsOptIn(bool value) async =>
      await prefs.setBool(_permissionConsentNotificationsOptInKey, value);

  Future<void> savePermissionConsentBluetoothOptIn(bool value) async =>
      await prefs.setBool(_permissionConsentBluetoothOptInKey, value);

  Future<void> savePermissionConsentMicrophoneOptIn(bool value) async =>
      await prefs.setBool(_permissionConsentMicrophoneOptInKey, value);

  Future<void> savePermissionConsentLocationOptIn(bool value) async =>
      await prefs.setBool(_permissionConsentLocationOptInKey, value);

  bool get glasslessModeEnabled => prefs.getBool(_glasslessModeKey) ?? false;

  Future<void> saveGlasslessModeEnabled(bool value) async =>
      await prefs.setBool(_glasslessModeKey, value);

  // One-time cleanup of old per-device preferences
  Future<void> cleanupOldAutoReconnectKeys() async {
    final keys = prefs.getAllKeys();
    for (final key in keys) {
      if (key.startsWith(_autoReconnectPrefix)) {
        await prefs.delete(key);
      }
    }
  }

  Future<void> clear() async {
    await prefs.delete(_userPrefsBlob);
    await prefs.delete(_tunePromptKey);
    await prefs.delete(_tuneTemperatureKey);
    await prefs.delete(_tuneLengthKey);
    await prefs.delete(_textToSpeechKey);
    await prefs.delete(_apiEndpointKey);
    await prefs.delete(_apiTokenKey);
    await prefs.delete(_apiHeaderKey);
    await prefs.delete(_customServerKey);
    await prefs.delete(_promptlessKey);
    await prefs.delete(_pairedDevice);
    await prefs.delete(_livekitToken);
    await prefs.delete(_userAcceptedTerms);
    await prefs.delete(_hasCompletedOnboarding);
    await prefs.delete(_connectedDevicesHistory);
    await prefs.delete(_deviceNicknames);
    await prefs.delete(_lastConnectedDevice);
    await prefs.delete(_globalAutoReconnectKey);
    await prefs.delete(_vasModeOverrideKey);
    await prefs.delete(_onDeviceTtsLanguageKey);
    await prefs.delete(_onDeviceTtsSpeedKey);
    await prefs.delete(_vlmEncodingEnabledKey);
    await prefs.delete(_realtimeInterruptionKey);
    await prefs.delete(_speakerLabDebugEnabledKey);
    await prefs.delete(_notesDiarizationLiveKey);
    await prefs.delete(_notesLivePreviewKey);
    await prefs.delete(_vasMicAnalyzerRecordingKey);
    await prefs.delete(_vasMicPipelineMonitorKey);
    await prefs.delete(_glasslessModeKey);
    await prefs.delete(_haloFirmwareCheckBypassKey);
    await prefs.delete(_haloTtsDisplayOffKey);
    await prefs.delete(_haloHudFontSizeKey);
    await prefs.delete(_haloConversationCaptionsKey);
    await prefs.delete(_haloTtsGain12Key);
    await prefs.delete(_haloTtsMakeupGainDbKey);
    await prefs.delete(_haloTtsCaptureLastReplyKey);
    await prefs.delete(_capturedSpeechNlpKey);
    await prefs.delete(_capturedSpeechNlpModeKey);
    await prefs.delete(_lkSessionIdsKey);
    // remove all lk_session_*
    await prefs.deleteByPrefix(_lkSessionPrefix);
    await prefs.delete(_profileUserId);
    await prefs.delete(_cachedUserIdKey);
    await prefs.delete(_languageCodeKey);
    await prefs.delete(_voiceKey);
    await prefs.delete(_audioOutputRouteKey);
    await prefs.delete(_photosEnabledKey);
    // No longer written; still cleared so older installs drop the value.
    await prefs.delete(_photoIntervalSecondsKey);
    await prefs.delete(_lkLastTabKey);
    await prefs.delete(_lkLastSessionKey);
    await prefs.delete(_lkLastSelectionUserKey);
    await prefs.delete(StorageKeys.haloSpeakerVolume);
    await prefs.delete(StorageKeys.permissionModalPrompted);
    await prefs.delete(StorageKeys.permissionServiceAutoPrompted);
    // Device-local consent: next account on this phone sees the sheet again.
    await prefs.delete(StorageKeys.permissionConsentSheetCompleted);
    await prefs.delete(StorageKeys.permissionConsentNotificationsOptIn);
    await prefs.delete(StorageKeys.permissionConsentBluetoothOptIn);
    await prefs.delete(StorageKeys.permissionConsentMicrophoneOptIn);
    await prefs.delete(StorageKeys.permissionConsentLocationOptIn);

    // Clear all device disconnect states and auto-reconnect preferences
    await prefs.deleteByPrefix(_deviceDisconnectPrefix);
    await prefs.deleteByPrefix(_autoReconnectPrefix);
    await prefs.deleteByPrefix(StorageKeys.onboardingBundlePrefix);
  }

  // ============ Transcription Logging (Config) ============
  Future<int> getLkMaxSessions() async =>
      prefs.getInt(ChatConstants.prefsMaxSessionsKey) ??
      ChatConstants.defaultMaxSessions;
  Future<void> setLkMaxSessions(int n) async =>
      prefs.setInt(ChatConstants.prefsMaxSessionsKey, n);

  Future<int> getLkMaxChunks() async =>
      prefs.getInt(ChatConstants.prefsMaxChunksKey) ??
      ChatConstants.defaultMaxChunksPerSession;
  Future<void> setLkMaxChunks(int n) async =>
      prefs.setInt(ChatConstants.prefsMaxChunksKey, n);

  Future<bool> getLkLoggingEnabled() async =>
      prefs.getBool(ChatConstants.prefsLoggingEnabledKey) ??
      ChatConstants.transcriptionLoggingEnabledDefault;
  Future<void> setLkLoggingEnabled(bool enabled) async =>
      prefs.setBool(ChatConstants.prefsLoggingEnabledKey, enabled);

  Future<bool> getLkRemoteSyncEnabled() async =>
      prefs.getBool(ChatConstants.prefsRemoteSyncEnabledKey) ??
      ChatConstants.remoteSyncEnabledDefault;
  Future<void> setLkRemoteSyncEnabled(bool enabled) async =>
      prefs.setBool(ChatConstants.prefsRemoteSyncEnabledKey, enabled);

  // ============ Transcription Sessions (Storage) ============
  Future<List<String>> getLkSessionIds() async {
    final raw = prefs.getString(_lkSessionIdsKey);
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      final list = (json.decode(raw) as List).cast<String>();
      return list;
    } catch (_) {
      return <String>[];
    }
  }

  Future<void> _saveLkSessionIds(List<String> ids) async {
    await prefs.setString(_lkSessionIdsKey, json.encode(ids));
  }

  Future<SessionLog?> getLkSession(String id) async {
    final raw = prefs.getString('$_lkSessionPrefix$id');
    if (raw == null) return null;
    try {
      return SessionLog.fromJsonString(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveLkSession(SessionLog log) async {
    await prefs.setString('$_lkSessionPrefix${log.id}', log.toJsonString());
  }

  /// Deletes every saved LiveKit transcript session.
  Future<void> clearLkSessions() async {
    await prefs.delete(_lkSessionIdsKey);
    await prefs.deleteByPrefix(_lkSessionPrefix);
  }

  Future<void> deleteLkSession(String id) async {
    await prefs.delete('$_lkSessionPrefix$id');
    final ids = await getLkSessionIds();
    ids.remove(id);
    await _saveLkSessionIds(ids);
  }

  // Create and index a new session; trims to max sessions
  Future<String> startLkSession({String? agentId, String? deviceId}) async {
    final id = DateTime.now().toUtc().toIso8601String();
    final log = SessionLog(
      id: id,
      startedAt: DateTime.now().toUtc(),
      agentId: agentId,
      deviceId: deviceId,
    );
    await _saveLkSession(log);
    final ids = await getLkSessionIds();
    ids.insert(0, id);
    final maxSessions = await getLkMaxSessions();
    while (ids.length > maxSessions) {
      final removed = ids.removeLast();
      await prefs.delete('$_lkSessionPrefix$removed');
    }
    await _saveLkSessionIds(ids);
    return id;
  }

  Future<void> appendLkSessionChunks(
    String id,
    List<TranscriptionChunk> chunks,
  ) async {
    final existing = await getLkSession(id);
    if (existing == null) return;
    final current = List<TranscriptionChunk>.from(existing.chunks);

    bool isTerminal(String s) {
      final t = s.trimRight();
      return t.endsWith('.') ||
          t.endsWith('!') ||
          t.endsWith('?') ||
          t.endsWith('…');
    }

    String mergeDelta(String prev, String next) {
      if (next.startsWith(prev)) return next;
      if (prev.startsWith(next)) return prev;
      final int maxK = prev.length < next.length ? prev.length : next.length;
      for (int k = maxK; k > 0; k--) {
        if (prev.endsWith(next.substring(0, k))) {
          return prev + next.substring(k);
        }
      }
      final spacer = (prev.endsWith(' ') || next.startsWith(' ')) ? '' : ' ';
      return prev + spacer + next;
    }

    for (final c in chunks) {
      final text = c.text.trim();
      if (text.isEmpty) continue;
      if (current.isEmpty) {
        current.add(c);
        continue;
      }

      final last = current.last;
      if (last.from == c.from) {
        // Same speaker — treat as continuation unless there is a clear utterance break
        final gap = c.tMs - last.tMs;
        final lastTerminal = isTerminal(last.text);
        final bool startNew = gap >= 1500 || (gap >= 900 && lastTerminal);

        // Robust similarity check to avoid splitting user lines when the final arrives
        String norm(String s) => s
            .toLowerCase()
            .replaceAll(RegExp(r"[^a-z0-9\s]"), "")
            .replaceAll(RegExp(r"\s+"), " ")
            .trim();
        final nLast = norm(last.text);
        final nText = norm(text);
        final bool isSuperset = nText.contains(nLast) || nLast.contains(nText);

        // If identical or cumulative final, replace last (no new entry)
        if (!startNew || isSuperset) {
          if (text == last.text || text.startsWith(last.text)) {
            current[current.length - 1] = TranscriptionChunk(
              tMs: c.tMs,
              from: c.from,
              text: text,
            );
            continue;
          }
          // Overlap/partial growth
          final mergedText = mergeDelta(last.text, text);
          current[current.length - 1] = TranscriptionChunk(
            tMs: c.tMs,
            from: c.from,
            text: mergedText,
          );
          continue;
        }
      }
      // Different speaker or hard break: before appending, drop if same as the
      // most recent chunk from this speaker (regardless of time).
      int k = current.length - 1;
      while (k >= 0 && current[k].from != c.from) {
        k--;
      }
      if (k >= 0) {
        String norm(String s) => s
            .toLowerCase()
            .replaceAll(RegExp(r"[^a-z0-9\s]"), "")
            .replaceAll(RegExp(r"\s+"), " ")
            .trim();
        if (norm(current[k].text) == norm(text)) {
          // Duplicate of the latest utterance from this speaker; ignore.
          continue;
        }
      }
      current.add(c);
    }

    final maxChunks = await getLkMaxChunks();
    if (current.length > maxChunks) {
      current.removeRange(0, current.length - maxChunks);
    }
    await _saveLkSession(existing.copyWith(chunks: current));
  }

  Future<void> endLkSession(String id) async {
    final existing = await getLkSession(id);
    if (existing == null) return;
    final closed = existing.copyWith(endedAt: DateTime.now().toUtc());
    await _saveLkSession(closed);
  }

  // Rename / title update for a session
  Future<void> setLkSessionTitle(String id, String title) async {
    final existing = await getLkSession(id);
    if (existing == null) return;
    await _saveLkSession(existing.copyWith(summary: title));
  }

  // Persist last tab and session selection
  Future<void> setChatLogsLastTab(String tab) async =>
      prefs.setString(_lkLastTabKey, tab);
  Future<String> getChatLogsLastTab() async =>
      prefs.getString(_lkLastTabKey) ?? ChatConstants.defaultLastTab;

  Future<void> setChatLogsLastSession(String? id) async {
    if (id == null) {
      await prefs.delete(_lkLastSessionKey);
    } else {
      await prefs.setString(_lkLastSessionKey, id);
    }
  }

  Future<String?> getChatLogsLastSession() async =>
      prefs.getString(_lkLastSessionKey);

  // Persist whether the last session selection state was a user choice.
  // This helps the overlay avoid auto-selecting a transcript after the user
  // explicitly cleared the selection.
  static const String _lkLastSelectionUserKey = StorageKeys.lkLastSelectionUser;
  Future<void> setChatLogsLastUserSelected(bool userSelected) async =>
      prefs.setBool(_lkLastSelectionUserKey, userSelected);
  Future<bool> getChatLogsLastUserSelected() async =>
      prefs.getBool(_lkLastSelectionUserKey) ?? false;
  Future<void> saveCachedUserId(String userId) async {
    await prefs.setString(_cachedUserIdKey, userId);
  }

  String? getCachedUserIdSync() {
    return prefs.getString(_cachedUserIdKey);
  }

  Map<String, dynamic> toJson() => {
    'tunePrompt': tunePrompt,
    'tuneTemperature': tuneTemperature,
    'tuneLength': tuneLength,
    'textToSpeech': textToSpeech,
    'apiEndpoint': apiEndpoint,
    'apiToken': apiToken,
    'apiHeader': apiHeader,
    'customServer': customServer,
    'promptless': promptless,
    'pairedDevice': pairedDevice,
  };

  String getTunePrompt() {
    String prompt = "";
    if (tunePrompt.isNotEmpty) {
      prompt += "$tunePrompt. ";
    }
    final TuneLength tuneLengthObj = TuneLength.values.firstWhere(
      (element) => element.index == tuneLength,
      orElse: () => TuneLength.standard,
    );
    switch (tuneLengthObj) {
      case TuneLength.shortest:
        prompt += "Limit responses to 1 to 3 words. ";
        break;
      case TuneLength.short:
        prompt += "Limit responses to 1 sentence. ";
        break;
      case TuneLength.standard:
        prompt += "Limit responses to 1 to 2 sentences. ";
        break;
      case TuneLength.long:
        prompt += "Limit responses to 1 short paragraph. ";
        break;
      case TuneLength.longest:
        prompt += "Limit responses to 2 paragraphs. ";
        break;
    }
    return prompt;
  }
}
