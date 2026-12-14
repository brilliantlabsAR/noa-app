import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Short-lived camera exploration center for Global presence bbox.
///
/// When set (search fly-to), global `update.users.list` uses this point for
/// viewport min/max instead of GPS. Cleared when recentering on self.
class MapExplorationCenter {
  const MapExplorationCenter({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

class MapExplorationCenterController extends Notifier<MapExplorationCenter?> {
  @override
  MapExplorationCenter? build() => null;

  void setCenter(double lat, double lng) {
    state = MapExplorationCenter(lat: lat, lng: lng);
  }

  void clear() {
    if (state == null) {
      return;
    }
    state = null;
  }
}

final mapExplorationCenterProvider =
    NotifierProvider<MapExplorationCenterController, MapExplorationCenter?>(
      MapExplorationCenterController.new,
    );
