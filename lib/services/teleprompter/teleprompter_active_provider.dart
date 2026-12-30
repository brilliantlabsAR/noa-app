import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';

final _log = Logger('TeleprompterActive');

/// True while a Teleprompter step owns the Halo display (layout 7). Standby
/// entry and the generic post-wake / capturing HUD restores stand aside: a
/// standby wake otherwise switches Halo to the speech layout over the text.
class TeleprompterActiveNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setActive(bool active) {
    if (active != state) {
      _log.info('[Teleprompter] display hold ${active ? 'ON' : 'OFF'}');
    }
    state = active;
  }
}

final teleprompterActiveProvider =
    NotifierProvider<TeleprompterActiveNotifier, bool>(
      TeleprompterActiveNotifier.new,
    );

/// A control for the running Teleprompter step: Halo button presses (the
/// step decides what a press means for its mode) or the run popup buttons.
enum TeleprompterControl {
  press,
  longPress,
  nextLine,
  togglePause,
  finish,

  /// "Keep going" on the auto-close countdown.
  keepGoing,
}

/// Broadcast of [TeleprompterControl]s. Halo clicks are sent here instead of
/// their usual actions while [teleprompterActiveProvider] is true.
final teleprompterControlProvider =
    Provider<StreamController<TeleprompterControl>>((ref) {
      final controller = StreamController<TeleprompterControl>.broadcast();
      ref.onDispose(controller.close);
      return controller;
    });
