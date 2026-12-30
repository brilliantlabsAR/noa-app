import 'dart:io';

import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter/foundation.dart';

import 'package:noa/core/utils/on_device_ai_capability.dart';

/// Developer-tools override for the resolved voice pipeline mode.
///
/// Debug builds only: [VasCapability.devPipelineOverrideEnabled] is
/// `kDebugMode`, so release builds never override the resolved pipeline.
///
/// Applied inside [VasCapability] so ALL capability gates (and therefore
/// `VoiceSessionMode.resolve()`, session model loading, and the
/// `VoiceSessionBehavior` routing) follow it consistently.
///
/// Overrides can only **restrict** below the hardware ceiling — forcing
/// [fullOnDevice] on hardware without the speech tier stays hybrid.
enum VasModeOverride {
  /// No override — hardware/platform resolution (production behavior).
  auto,

  /// Force hybrid: on-device VAD + wake word, cloud agent STT/TTS.
  hybridListening,

  /// Prefer full on-device speech (only effective when hardware supports it).
  fullOnDevice;

  static VasModeOverride fromName(String? name) {
    return VasModeOverride.values.firstWhere(
      (v) => v.name == name,
      orElse: () => VasModeOverride.auto,
    );
  }
}

/// Central capability gate for on-device Voice Activity Service (VAD + Wake Word).
///
/// **Tiered Android VAS:**
/// - **Listening** (VAD + wake word): required for [isSupported] with Halo.
/// - **Speech** (Whisper + on-device TTS): optional — when absent, cloud STT/TTS is used.
///
/// iOS always runs full on-device speech. There is no cloud-only pipeline:
/// every voice session is hybrid or full on-device.
abstract final class VasCapability {
  VasCapability._();

  static const bool _androidEnabled = true;

  // Debug-only: store/profile binaries cannot override the resolved pipeline
  // even if a leftover pref or the Dev Tools selector would have.
  static const bool devPipelineOverrideEnabled = kDebugMode;

  /// Dev-tools pipeline override. Hydrated from [UserPrefs.vasModeOverride]
  /// in `main.dart` and kept in sync by `VasModeOverrideNotifier`.
  /// Inert when [devPipelineOverrideEnabled] is `false`.
  static VasModeOverride _modeOverride = VasModeOverride.auto;

  static void setModeOverride(VasModeOverride override) {
    if (!devPipelineOverrideEnabled) {
      assert(
        override == VasModeOverride.auto,
        'VasModeOverride is disabled for production '
        '(VasCapability.devPipelineOverrideEnabled == false) — '
        'remove the dev-tools override caller.',
      );
      _modeOverride = VasModeOverride.auto;
      return;
    }
    _modeOverride = override;
  }

  static VasModeOverride get modeOverride =>
      devPipelineOverrideEnabled ? _modeOverride : VasModeOverride.auto;

  static bool isPlatformSupported() {
    return Platform.isIOS || (Platform.isAndroid && _androidEnabled);
  }

  /// Hardware/platform speech-tier support, ignoring dev overrides.
  static bool isSpeechHardwareCapable() {
    if (Platform.isIOS) {
      return true;
    }
    if (Platform.isAndroid && _androidEnabled) {
      return OnDeviceAiCapability.isSpeechHardwareSupportedSync();
    }
    return false;
  }

  /// True when VAD + wake word can run on this phone (hybrid or full VAS).
  ///
  /// Every supported phone runs the listening tier: Android pins VAD to CPU
  /// and falls back to the CPU wake-word bundle, so a failed listening probe
  /// no longer drops the session to a cloud pipeline — a model that cannot
  /// load surfaces as a load error instead.
  static bool isOnDeviceListeningSupported() {
    return isPlatformSupported();
  }

  /// The bound session talks to a realtime agent (the user's own OpenAI /
  /// Gemini key): it hears the mic and answers in its own voice, so this
  /// session must not use on-device Whisper / TTS. Set where the session
  /// mode is resolved (device bind, phone-mode init, key change); like the
  /// hybrid override above, every capability gate below follows it — mic
  /// uplink, agent audio playback, output mode, session model readiness.
  static bool _realtimeAgentSession = false;

  static bool get realtimeAgentSession => _realtimeAgentSession;

  static void setRealtimeAgentSession(bool realtime) {
    _realtimeAgentSession = realtime;
    setOwnRealtimeKeySaved(realtime);
  }

  /// False with an own OpenAI / Gemini key: that agent ends turns itself and
  /// takes no `commit_turn`, so the Smart Turn model has nothing to decide.
  /// Known before the session is bound: the Home model load runs earlier.
  static bool _smartTurnNeeded = true;

  static bool get smartTurnNeeded => _smartTurnNeeded;

  static void setOwnRealtimeKeySaved(bool saved) {
    _smartTurnNeeded = !saved;
  }

  /// The on-device voice models (Whisper + TTS) are not on the phone and
  /// it has no room to download them: speak through the cloud until it
  /// does (product rule: fall back to cloud voice, never block). Set before
  /// the session mode is resolved; every capability gate below follows it,
  /// so nothing tries to download or load them meanwhile.
  static bool _voiceModelsNoRoom = false;

  static bool get voiceModelsNoRoom => _voiceModelsNoRoom;

  static void setVoiceModelsNoRoom(bool noRoom) {
    _voiceModelsNoRoom = noRoom;
  }

  /// This phone would run voice on-device (ignoring storage): hardware can,
  /// no hybrid override, not a realtime-agent session.
  static bool wantsOnDeviceSpeech() {
    if (modeOverride == VasModeOverride.hybridListening ||
        _realtimeAgentSession) {
      return false;
    }
    return isSpeechHardwareCapable();
  }

  /// True when Whisper + TTS can run on-device (full VAS speech path).
  static bool isOnDeviceSpeechSupported() {
    return wantsOnDeviceSpeech() && !_voiceModelsNoRoom;
  }

  /// True for hybrid or full Halo VAS (local VAD + wake word).
  static bool isSupported([BrilliantDevice? device]) {
    if (!isOnDeviceListeningSupported()) {
      return false;
    }

    if (device == null) {
      return true;
    }

    // Frame has no working voice path (docs/VOICE_MODES.md).
    return device.type == BrilliantDeviceType.halo;
  }

  /// True when Halo VAS uses on-device STT and TTS (not cloud speech).
  static bool isFullOnDeviceVasSupported([BrilliantDevice? device]) {
    return isSupported(device) && isOnDeviceSpeechSupported();
  }

  /// Hybrid: local listening models, cloud agent speech (STT/TTS).
  static bool isHybridVasSupported([BrilliantDevice? device]) {
    return isSupported(device) && !isOnDeviceSpeechSupported();
  }

  /// True when STT/TTS are handled by the cloud agent (hybrid).
  ///
  /// Phone mode (`device == null`) uses the same rule: hybrid Android keeps
  /// local wake-word gating but routes speech through LiveKit.
  static bool usesCloudAgentSpeech([BrilliantDevice? device]) {
    return !isFullOnDeviceVasSupported(device);
  }
}
