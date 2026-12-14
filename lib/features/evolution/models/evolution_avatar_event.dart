import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';

/// Evolution's entry in the callout over the avatar, or null for none.
///
/// A question that waits, a failure and a finished evolution need the player;
/// "Evolving…" only waits (it can sit there for a long time).
AvatarEvent? evolutionAvatarEvent(EvolutionState state) {
  if (!state.showsBadge) {
    return null;
  }
  switch (state.phase) {
    case EvolutionPhase.submitted:
      return AvatarEvent(
        kind: AvatarEventKind.evolution,
        calloutLabel: state.submittedStale
            ? InteractionConstants.evolutionStaleBadge
            : InteractionConstants.evolutionEventEvolving,
        title: InteractionConstants.evolutionFailedCardLabel,
        subtitle: InteractionConstants.evolutionEventEvolving,
        needsPlayer: false,
      );
    case EvolutionPhase.complete:
      return const AvatarEvent(
        kind: AvatarEventKind.evolution,
        calloutLabel: 'Evolved!',
        title: InteractionConstants.evolutionFailedCardLabel,
        subtitle: InteractionConstants.evolutionEventComplete,
        needsPlayer: true,
        isBlue: true,
      );
    case EvolutionPhase.idle:
    case EvolutionPhase.ready:
    case EvolutionPhase.loading:
    case EvolutionPhase.answering:
    case EvolutionPhase.submitting:
      final failed = state.showsFailure;
      return AvatarEvent(
        kind: AvatarEventKind.evolution,
        calloutLabel: failed
            ? InteractionConstants.evolutionFailedBadge
            : InteractionConstants.evolutionCalloutReady,
        title: InteractionConstants.evolutionFailedCardLabel,
        subtitle: failed
            ? InteractionConstants.evolutionEventFailed
            : InteractionConstants.evolutionEventReady,
        needsPlayer: true,
      );
  }
}
