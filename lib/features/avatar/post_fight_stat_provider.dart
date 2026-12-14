import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Post-fight match synopsis (`carryover_text` on PvC/PvP battle-over). A
/// non-null value keeps the Growth HUD visible when the result lands on a page
/// other than home (see NavigationShell); the text itself is no longer shown.
///
/// Set by [EncounterController.exitEncounter] just before it resets to idle.
/// Cleared by [PlayerStatCardOverlay] when the card is dismissed.
class PostFightStatNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setNarrative(String narrative) {
    state = narrative;
  }

  void clear() {
    state = null;
  }
}

final postFightStatProvider = NotifierProvider<PostFightStatNotifier, String?>(
  PostFightStatNotifier.new,
);
