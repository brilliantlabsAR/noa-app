import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One-shot "open the new mini app form" for MiniApps, set from outside the
/// page (the Home checklist). MiniApps may not be built yet when it is set,
/// so the page checks it on mount as well as listening.
class PendingProgramCreate extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  void clear() => state = false;
}

final pendingProgramCreateProvider =
    NotifierProvider<PendingProgramCreate, bool>(PendingProgramCreate.new);
