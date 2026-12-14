import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Mic-button chrome for connect→converse (only after a mic tap).
enum MicSessionPhase { idle, connecting, conversing, error }

/// Soft mic-initiated session latch. Manual Settings/connect never sets
/// [connecting]; call [yieldToManual] so mic wait cancels without blocking them.
class MicSessionFlowController extends Notifier<MicSessionPhase> {
  int _gen = 0;
  Timer? _errorClearTimer;

  @override
  MicSessionPhase build() {
    ref.onDispose(() {
      _errorClearTimer?.cancel();
    });
    return MicSessionPhase.idle;
  }

  int get generation => _gen;

  bool isMicOwned(int gen) =>
      gen == _gen &&
      (state == MicSessionPhase.connecting ||
          state == MicSessionPhase.conversing);

  /// Begin a mic-owned connect (or reconnect). Bumps [generation].
  int startFromMic() {
    _errorClearTimer?.cancel();
    _gen++;
    state = MicSessionPhase.connecting;
    return _gen;
  }

  void markConversing() {
    if (state == MicSessionPhase.idle || state == MicSessionPhase.error) {
      return;
    }
    state = MicSessionPhase.conversing;
  }

  void markError() {
    _errorClearTimer?.cancel();
    state = MicSessionPhase.error;
    _errorClearTimer = Timer(const Duration(seconds: 3), () {
      if (state == MicSessionPhase.error) {
        state = MicSessionPhase.idle;
      }
    });
  }

  /// User took over via Settings / mode switch / manual reconnect.
  void yieldToManual() {
    _errorClearTimer?.cancel();
    _gen++;
    state = MicSessionPhase.idle;
  }

  void clear() {
    _errorClearTimer?.cancel();
    _gen++;
    state = MicSessionPhase.idle;
  }
}

final micSessionFlowProvider =
    NotifierProvider<MicSessionFlowController, MicSessionPhase>(
      MicSessionFlowController.new,
    );
