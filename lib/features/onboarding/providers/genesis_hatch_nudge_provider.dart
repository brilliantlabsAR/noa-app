import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown above the embryo after product tour when avatar-ready is waiting.
/// Tap the avatar to start the hatch ceremony.
class GenesisHatchNudgeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void show() {
    if (state) {
      return;
    }
    state = true;
  }

  void hide() {
    if (!state) {
      return;
    }
    state = false;
  }
}

final genesisHatchNudgeProvider =
    NotifierProvider<GenesisHatchNudgeNotifier, bool>(
      GenesisHatchNudgeNotifier.new,
    );
