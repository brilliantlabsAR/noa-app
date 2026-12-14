import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// True once Home has drawn its map (or has no map to draw), plus a short
/// beat. Prompts nobody asked for at launch (a waiting Shadow, an advice ask)
/// wait for it, so the first seconds on Home do not swap the avatar slot.
///
/// Stays true for the rest of the run. A safety timer sets it in case Home
/// never draws (no tiles, or another screen first).
class HomeSettledController extends Notifier<bool> {
  /// Longest a launch prompt waits for Home.
  static const Duration maxWait = Duration(seconds: 8);

  Timer? _fallback;

  @override
  bool build() {
    _fallback = Timer(maxWait, markSettled);
    ref.onDispose(() => _fallback?.cancel());
    return false;
  }

  void markSettled() {
    _fallback?.cancel();
    if (!ref.mounted || state) {
      return;
    }
    state = true;
  }
}

final homeSettledProvider = NotifierProvider<HomeSettledController, bool>(
  HomeSettledController.new,
);
