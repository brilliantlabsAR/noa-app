import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/sound_asset_constants.dart';
import 'package:noa/services/route_aware_sound_service.dart';

/// Subtle ping when LiveKit enters conversing (mic-send / user-speech window).
///
/// Delegates to [RouteAwareSoundService] so playback follows the selected route.
final listeningCueSoundServiceProvider = Provider<ListeningCueSoundService>((
  ref,
) {
  return ListeningCueSoundService(ref);
});

class ListeningCueSoundService {
  ListeningCueSoundService(this._ref);

  final Ref _ref;

  static const String assetPath = SoundAssetConstants.conversing;

  /// Fire-and-forget cue on the currently selected audio route.
  void play() {
    _ref.read(routeAwareSoundServiceProvider).play(assetPath);
  }

  /// Same as [play] — kept for call sites that historically forced Halo.
  void playOnHalo() {
    play();
  }

  Future<void> stop() {
    return _ref.read(routeAwareSoundServiceProvider).stop();
  }

  void dispose() {}
}
