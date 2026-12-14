import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/services/route_aware_sound_service.dart';

/// BLE connection lifecycle cues (connect start / ready / disconnect).
///
/// Plays on the user's selected audio route via [RouteAwareSoundService].
final bleConnectionSoundServiceProvider = Provider<BleConnectionSoundService>((
  ref,
) {
  return BleConnectionSoundService(ref);
});

class BleConnectionSoundService {
  BleConnectionSoundService(this._ref);

  final Ref _ref;

  /// Start of user-visible Bluetooth connect process.
  void playConnecting() {
    _ref
        .read(routeAwareSoundServiceProvider)
        .play(SoundAssetConstants.bleConnecting);
  }

  /// Device fully connected / post-connection setup complete.
  void playConnected() {
    _ref
        .read(routeAwareSoundServiceProvider)
        .play(SoundAssetConstants.bleConnected);
  }

  /// Device disconnected (user or link loss). Prefer calling while BLE still
  /// up when Halo route is selected so LC3 can deliver; otherwise falls back
  /// to phone speaker.
  void playDisconnected() {
    _ref
        .read(routeAwareSoundServiceProvider)
        .play(SoundAssetConstants.bleDisconnected);
  }
}
