/// Who owns the shared on-device voice UX (TTS + form-fill STT) surface.
///
/// Used by [VoiceInteractionCoordinator] for preemption and epoch checks.
enum VoiceSessionOwner {
  none,

  /// Genesis questionnaire overlay ([ChatOverlayNotifier.showingQuestionnaire]).
  genesis,

  /// PvE / PvP / non-combat PvE HUD ([EncounterController] not idle).
  encounter,

  /// Avatar evolution Q&A overlay ([EvolutionNotifier] conversation open).
  evolution,

  /// An NPC talking in the overlay ([npcTalkProvider] active): its lines are
  /// read aloud by on-device TTS.
  npcTalk,

  /// Simple program run using on-device TTS (e.g. [SimpleProgramExecutor]).
  miniApp,
}
