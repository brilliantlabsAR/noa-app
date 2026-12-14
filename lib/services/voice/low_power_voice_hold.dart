import 'dart:async';

import 'package:logging/logging.dart';

final _log = Logger('LowPowerVoiceHold');

/// Lets a voice session start wait for the Low Power Mode / Battery Saver
/// answer before it starts on-device voice. Filled in by
/// `lowPowerVoiceHintProvider` (which itself watches the LiveKit controller,
/// so the controller cannot read that provider directly).
abstract final class LowPowerVoiceHold {
  static Future<void> Function()? _ask;
  static final StreamController<void> _nudges =
      StreamController<void>.broadcast();

  /// Set by the prompt provider; null clears it.
  static set ask(Future<void> Function()? value) => _ask = value;

  /// The user tried to start voice again while the start was waiting (after
  /// "Turn off"): the prompt checks power saving again and asks again if it
  /// is still on.
  static Stream<void> get nudges => _nudges.stream;

  /// Called when a session start is skipped because one is already waiting.
  static void nudge() => _nudges.add(null);

  /// Called by a voice session start once its voice mode is known. Returns
  /// at once unless the prompt is due (power saving on, on-device voice,
  /// Noa on screen); then returns after the user chooses "Keep going" or
  /// power saving is off. Never throws.
  static Future<void> beforeVoiceStart() async {
    final ask = _ask;
    if (ask == null) {
      return;
    }
    try {
      await ask();
    } catch (e) {
      _log.warning('[POWER] prompt before voice failed: $e');
    }
  }
}
