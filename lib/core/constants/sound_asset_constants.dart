/// Bundled short SFX paths (mono 16 kHz s16 WAV — phone + Halo LC3).
abstract final class SoundAssetConstants {
  SoundAssetConstants._();

  /// Conversing cue + BLE connect-start + mic listen-start.
  static const String conversing = 'assets/sounds/conversing_sound.wav';

  /// Alias — same asset as [conversing].
  static const String bleConnecting = conversing;

  /// Mic listen start (MiniApp mic node / speaker enrollment timer).
  static const String micListenStart = conversing;

  /// Mic listen stop / mute cue.
  static const String micMute = 'assets/sounds/mic_mute.wav';

  static const String bleConnected = 'assets/sounds/ble_connected.wav';
  static const String bleDisconnected = 'assets/sounds/ble_disconnected.wav';

  /// "+XP" coin, on whatever output the user picked (Halo, phone, headset).
  static const String xpCoin = 'assets/sounds/xp_coin.wav';
}
