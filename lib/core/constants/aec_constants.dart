import 'dart:io';

/// Constants for phone/Halo AEC preferences (platform builtin vs off).
///
/// - **Phone / glassless:** OS AEC via [AecMode.builtin]
///   (`record` echoCancel + voiceCommunication / voiceChat).
/// - **Halo:** firmware AEC on-device; Dart does not process capture PCM.
abstract final class AecConstants {
  AecConstants._();

  static const String channelName = 'xyz.brilliant.noa/aec_bridge';

  /// Halo mic / LC3 — always 16 kHz.
  static const int captureSampleRate = 16000;

  /// On-device TTS native output + phone-speaker playout rate.
  ///
  /// Both platforms request 16 kHz via Qlip `output_sample_rate` in infer JSON.
  /// Matches Halo mic/LC3 capture and avoids app-layer resampling.
  static const int ttsNativeSampleRate = 16000;

  /// @deprecated Use [ttsNativeSampleRate]. Kept for phone-speaker paths.
  static int get renderSampleRate => ttsNativeSampleRate;

  /// Halo speaker LC3 playback rate — always 16 kHz (firmware + Lua).
  static const int haloSpeakerRenderSampleRate = 16000;

  /// Virtual playback head latency for Halo speaker (200 ms @ 16 kHz).
  static const int haloPlaybackLatencyFrames = 3200;

  static const String modeOff = 'off';
  static const String modeBuiltin = 'builtin';

  /// Fallback when no platform-specific default applies.
  static const AecMode defaultAecMode = AecMode.off;

  /// Default for new installs (no persisted [StorageKeys.aecMode] yet).
  /// iOS/Android phone mic: platform builtin AEC (SDK voice_assistant).
  /// Halo mic sessions ignore this and use firmware AEC.
  static AecMode defaultAecModeForPlatform() {
    if (Platform.isIOS || Platform.isAndroid) {
      return AecMode.builtin;
    }
    return defaultAecMode;
  }

  /// Default for new installs (no persisted realtime-interruption key yet).
  static const bool defaultRealtimeInterruptionEnabled = true;
}

/// Persisted AEC mode for developer tools / phone capture.
enum AecMode {
  off(AecConstants.modeOff),
  builtin(AecConstants.modeBuiltin);

  const AecMode(this.nativeValue);

  final String nativeValue;

  static AecMode fromNative(String? value) {
    return switch (value) {
      AecConstants.modeOff => AecMode.off,
      AecConstants.modeBuiltin => AecMode.builtin,
      _ => AecConstants.defaultAecModeForPlatform(),
    };
  }
}
