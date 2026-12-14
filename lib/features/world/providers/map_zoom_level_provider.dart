import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'map_zoom_level_provider.g.dart';

/// Map chrome (collapsed Talk-to-Noa bubble). Independent of the map tools FAB.
///
/// Default **on** on Local — bubble stays visible; no swipe toggle.
/// Global zoom forces chrome off via [MapZoomLevelNotifier.setLevel].
/// Does not change pin layout or PersistentAvatar size.
class MapHomeChromeController extends Notifier<bool> {
  @override
  bool build() => true;

  void setEnabled(bool enabled) {
    if (state == enabled) {
      return;
    }
    state = enabled;
  }
}

final mapHomeChromeProvider = NotifierProvider<MapHomeChromeController, bool>(
  MapHomeChromeController.new,
);

/// Bumped on every committed two-finger pinch, even when already on that rung.
class MapPinchCommitTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final mapPinchCommitTickProvider = NotifierProvider<MapPinchCommitTick, int>(
  MapPinchCommitTick.new,
);

/// Bumped every time Home is entered or returned to, even when already on
/// Local (a same-rung [MapZoomLevelNotifier.setLevel] notifies no one). The
/// map recentres on the player when nothing on it holds focus.
class MapHomeRecenterTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

final mapHomeRecenterTickProvider = NotifierProvider<MapHomeRecenterTick, int>(
  MapHomeRecenterTick.new,
);

@Riverpod(keepAlive: true)
class MapZoomLevelNotifier extends _$MapZoomLevelNotifier {
  @override
  MapZoomLevel build() => MapZoomLevel.local;

  void setLevel(MapZoomLevel level) {
    if (state == level) {
      if (level.allowsMapChrome) {
        ref.read(mapHomeChromeProvider.notifier).setEnabled(true);
      } else {
        ref.read(mapHomeChromeProvider.notifier).setEnabled(false);
      }
      return;
    }
    state = level;
    if (level.allowsMapChrome) {
      ref.read(mapHomeChromeProvider.notifier).setEnabled(true);
    } else {
      ref.read(mapHomeChromeProvider.notifier).setEnabled(false);
    }
  }

  /// Pinch out ladder: Local → World.
  void pinchOut() {
    setLevel(state.pinchOut);
  }

  /// Pinch in ladder: World → Local.
  void pinchIn() {
    setLevel(state.pinchIn);
  }

  /// Reset to Local framing after Lab swipe back (chrome on).
  void enterHomeTab() {
    setLevel(MapZoomLevel.local);
    ref.read(mapHomeRecenterTickProvider.notifier).bump();
  }
}
