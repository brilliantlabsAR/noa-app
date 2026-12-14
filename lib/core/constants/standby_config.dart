/// Defaults and bounds for VAS voice-idle → device standby.
abstract final class StandbyConfig {
  StandbyConfig._();

  static const Duration defaultSilenceTimeout = Duration(seconds: 15);
  static const bool defaultListenOnWake = true;

  /// Max attempts for Halo display hint after standby wake (retry only on failure).
  static const int displayWakeRetryCount = 3;
  static const Duration displayWakeRetryDelay = Duration(milliseconds: 200);

  /// Wait for Lua [render_wake_layout] + "Wake layout ready" after device wake.
  static const Duration luaWakeLayoutTimeout = Duration(milliseconds: 1500);

  /// Hard cap for standby capturing-hint restore (Lua wait + BLE text push).
  /// Prevents the display queue from blocking for minutes while backgrounded.
  static const Duration displayRestoreTimeout = Duration(seconds: 5);

  /// Per-write timeout for display BLE sends (background GATT can stall).
  static const Duration displayBleWriteTimeout = Duration(seconds: 2);

  /// Delay AAD WW wall-clock until this much PCM is buffered (empty prewake).
  static const int aadWwArmMinPcmSamples = 3200; // ~200ms @ 16kHz

  /// Max wait for first PCM before arming empty AAD WW window anyway.
  static const Duration aadWwArmPcmWait = Duration(milliseconds: 800);

  /// After a device wake, block voice-idle standby re-entry so a stale silence
  /// clock or in-flight [enterStandbyFromVoiceIdle] cannot instantly re-pause VAS.
  static const Duration postWakeStandbyCooldown = Duration(seconds: 8);

  /// Ignore VAD onset bleed for the standby silence clock after device wake.
  static const Duration postWakeSpeechIgnoreForStandby = Duration(seconds: 20);

  /// Roll back phone-side standby if Lua never confirms entry.
  static const Duration standbyEntryConfirmTimeout = Duration(seconds: 5);

  static const Duration devMinSilenceTimeout = Duration(seconds: 10);
  static const Duration devMaxSilenceTimeout = Duration(minutes: 5);

  static const int defaultSilenceTimeoutSec = 15;
  static const int devMinSilenceTimeoutSec = 10;
  static const int devMaxSilenceTimeoutSec = 300;

  // ── Standby wake → Hey Noa ───────────────────────────────────────────────

  /// WW threshold during the post-standby grace window — wake audio is
  /// clipped (mic starts at the AAD trigger), so idle 0.6 misses real wakes.
  /// Keep above 0.5 so ambient / other-person AAD cannot walk into conversing.
  static const double postStandbyWwGraceThreshold = 0.55;

  /// Speaker-ID cosine floor during post-standby grace (AAD WW only).
  /// First wake clips the enrollment window — idle 0.25 can reject real
  /// owners (~0.17–0.22) until the rolling buffer fills. 0.15 let other
  /// voices through; 0.22 still sits under idle while rejecting noise.
  static const double postStandbySpeakerVerifyThreshold = 0.22;

  /// Barge-in WW overlap stride (half of 80 ms chunk). Idle + post-standby WW
  /// feed contiguous chunks — the streaming model must see each sample once.
  static const int aadPrewakeWwStrideSamples = 640;

  /// Keep WW armed through brief pauses after AAD voice wake.
  static const Duration aadWwSilenceHold = Duration(seconds: 4);

  /// Post-AAD WW: minimum listen before empty-window early abort.
  /// Avoids closing before a late "Hey Noa" can score.
  static const Duration aadWwEmptyAbortMinListen = Duration(milliseconds: 1000);

  /// Post-AAD WW: require this many scored chunks before empty abort
  /// (~1s of contiguous 80 ms chunks).
  static const int aadWwEmptyAbortMinChunks = 13;

  /// Post-AAD WW: if running peak stays below this (≪ accept threshold),
  /// treat as false AAD wake and return to VAD early.
  static const double aadWwEmptyAbortMaxPeak = 0.05;
}
