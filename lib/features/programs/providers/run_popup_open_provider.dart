import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Program id whose run popup is on screen, or null.
///
/// Lets a voice-started run skip opening a second popup, and lets the Play
/// Media dialog stand down while the popup already shows the output.
class RunPopupOpenNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void opened(String programId) {
    state = programId;
  }

  void closed(String programId) {
    if (state == programId) {
      state = null;
    }
  }
}

final runPopupOpenProvider = NotifierProvider<RunPopupOpenNotifier, String?>(
  RunPopupOpenNotifier.new,
);
