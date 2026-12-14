import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Counts taps on the empty map while location is off. Each tap shows the
/// "Location is off" note again, so the player learns why there is no map
/// only when they try to use it.
class MapLocationOffTapController extends Notifier<int> {
  @override
  int build() => 0;

  void tapped() {
    state = state + 1;
  }
}

final mapLocationOffTapProvider =
    NotifierProvider<MapLocationOffTapController, int>(
      MapLocationOffTapController.new,
    );
