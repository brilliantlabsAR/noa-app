import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';

/// Whether the open chat shows the mini app run line: while a run is active,
/// then for [lingerAfterEnd] after it ends. The chat list makes room for it
/// above the dock, so it never covers a message.
class MiniAppRunChipVisibleNotifier extends Notifier<bool> {
  static const Duration lingerAfterEnd = Duration(seconds: 4);

  Timer? _hideTimer;

  @override
  bool build() {
    ref.onDispose(() => _hideTimer?.cancel());
    final status = ref.watch(programRunStatusProvider);
    _hideTimer?.cancel();
    _hideTimer = null;
    if (status == null) {
      return false;
    }
    if (status.isActive) {
      return true;
    }
    final finishedAt = status.finishedAt;
    if (finishedAt == null) {
      return false;
    }
    final left = lingerAfterEnd - DateTime.now().difference(finishedAt);
    if (left <= Duration.zero) {
      return false;
    }
    _hideTimer = Timer(left, () => state = false);
    return true;
  }
}

final miniAppRunChipVisibleProvider =
    NotifierProvider<MiniAppRunChipVisibleNotifier, bool>(
      MiniAppRunChipVisibleNotifier.new,
    );
