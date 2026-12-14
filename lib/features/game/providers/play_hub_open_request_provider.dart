import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Asks the header to open the Play hub sheet (the "+" action) without the
/// caller importing Play-hub UI. Each [PlayHubOpenRequest.request] bumps the
/// tick; the header listens and runs its own "+" tap.
class PlayHubOpenRequest extends Notifier<int> {
  @override
  int build() => 0;

  void request() {
    state = state + 1;
  }
}

final playHubOpenRequestProvider = NotifierProvider<PlayHubOpenRequest, int>(
  PlayHubOpenRequest.new,
);
