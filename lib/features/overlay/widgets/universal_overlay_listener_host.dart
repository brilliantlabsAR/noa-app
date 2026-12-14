import 'package:material_ui/material_ui.dart';

/// Callback surface for [UniversalOverlayListeners] so side effects stay out
/// of the main overlay [build] method.
abstract interface class UniversalOverlayListenerHost {
  BuildContext get listenerContext;

  TextEditingController get moveInputController;

  int get combatNpcReadyRound;

  bool get showAcceptPrompt;

  void setShowAcceptPrompt(bool value);

  void armEncounterMovePrompt(int roundNumber);

  void requestRebuild();

  /// Clears the stale typing-ready gate when combat leaves [pickingMove] so a
  /// round_resolved → taunt → pickingMove cycle does not re-arm the mic before
  /// the new carryover bubble has typed and spoken.
  void resetCombatNpcReadyRound();
}
