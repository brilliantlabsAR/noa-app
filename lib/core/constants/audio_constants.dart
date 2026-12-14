/// Audio output route string constants shared across the app.
///
/// These values are the canonical strings passed to
/// [AudioManagementService.setAudioDevice] and persisted in [UserPrefs].
/// This is the single source of truth — all callers MUST reference
/// this class and MUST NOT use raw string literals.
///
/// See also: [LiveKitConfig] where these constants are re-exported as
/// convenience aliases so existing LiveKit code needs no extra import.
abstract final class AudioConstants {
  AudioConstants._();

  /// Phone loudspeaker / Halo built-in speaker.
  static const String speaker = 'speaker';

  /// Bluetooth A2DP or HFP headset / Halo BLE speaker.
  static const String bluetooth = 'bluetooth';

  /// Wired or AirPod headphones (3.5 mm or Lightning).
  static const String headphones = 'headphones';

  /// Earpiece (receiver) — the small speaker on the top of the phone.
  static const String earpiece = 'earpiece';

  /// Let the OS choose the best output automatically.
  static const String auto = 'auto';

  /// Muted — no audio output; TTS is suppressed.
  static const String none = 'none';
}
