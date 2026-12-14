import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Paint "me" as a SymbolLayer pin and hide PersistentAvatar.
///
/// Search fly-to on Local/Home: camera moves, self stays at GPS.
class MapPinSelfOnMapController extends Notifier<bool> {
  @override
  bool build() => false;

  void setEnabled(bool enabled) {
    if (state == enabled) {
      return;
    }
    state = enabled;
  }
}

final mapPinSelfOnMapProvider =
    NotifierProvider<MapPinSelfOnMapController, bool>(
      MapPinSelfOnMapController.new,
    );

/// True once Global has published a drawable self symbol.
class NativeSelfPinPaintedController extends Notifier<bool> {
  @override
  bool build() => false;

  void setPainted(bool painted) {
    if (state == painted) {
      return;
    }
    state = painted;
  }
}

final nativeSelfPinPaintedProvider =
    NotifierProvider<NativeSelfPinPaintedController, bool>(
      NativeSelfPinPaintedController.new,
    );
