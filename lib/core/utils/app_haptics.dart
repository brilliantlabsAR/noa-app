import 'dart:async';

import 'package:flutter/services.dart';

/// Named haptics for in-app moments, so the same kind of event always feels
/// the same. Fire-and-forget; devices without haptics ignore them.
abstract final class AppHaptics {
  static const Duration _gap = Duration(milliseconds: 90);

  /// "+XP" earned: a quick double tap, like a coin landing.
  static void reward() {
    unawaited(
      _sequence([HapticFeedback.mediumImpact, HapticFeedback.lightImpact]),
    );
  }

  /// Something arrived while the app is open (a push shown as an in-app
  /// toast): two light taps, so it is felt without being alarming. The
  /// system notification does this itself when the app is not in front.
  static void notify() {
    unawaited(
      _sequence([HapticFeedback.lightImpact, HapticFeedback.lightImpact]),
    );
  }

  /// A small step of progress (one box of a meter filling).
  static void tick() {
    unawaited(HapticFeedback.lightImpact());
  }

  /// Right answer, a win, something saved.
  static void success() {
    unawaited(HapticFeedback.mediumImpact());
  }

  /// Wrong answer or a loss: one firm thud.
  static void miss() {
    unawaited(HapticFeedback.heavyImpact());
  }

  /// A big moment (the avatar hatching): two strong pulses.
  static void celebrate() {
    unawaited(
      _sequence([HapticFeedback.heavyImpact, HapticFeedback.heavyImpact]),
    );
  }

  static Future<void> _sequence(List<Future<void> Function()> pulses) async {
    for (var i = 0; i < pulses.length; i++) {
      if (i > 0) {
        await Future<void>.delayed(_gap);
      }
      try {
        await pulses[i]();
      } catch (_) {
        return;
      }
    }
  }
}
