import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final _log = Logger('HaloTextHold');

/// True while a live text step (Teleprompter, Live Captions, Live
/// Translator) owns the Halo display (layouts 7 and 8). Standby
/// entry and the generic post-wake / capturing HUD restores stand aside: a
/// standby wake otherwise switches Halo to the speech layout over the text.
class HaloTextHoldNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool active) {
    if (active != state) {
      _log.info('[HaloText] display hold ${active ? 'ON' : 'OFF'}');
    }
    state = active;
  }
}

final haloTextHoldProvider = NotifierProvider<HaloTextHoldNotifier, bool>(
  HaloTextHoldNotifier.new,
);

/// A control for the running live text step: Halo button presses (the
/// step decides what a press means for its mode) or the run popup buttons.
enum HaloTextControl {
  press,
  longPress,
  nextLine,
  togglePause,
  finish,

  /// "Keep going" on the auto-close countdown.
  keepGoing,
}

/// Broadcast of [HaloTextControl]s. Halo clicks are sent here instead of
/// their usual actions while [haloTextHoldProvider] is true.
final haloTextControlProvider = Provider<StreamController<HaloTextControl>>((
  ref,
) {
  final controller = StreamController<HaloTextControl>.broadcast();
  ref.onDispose(controller.close);
  return controller;
});
