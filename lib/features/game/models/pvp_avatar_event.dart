import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';

/// One avatar event per match waiting on the player — the same bubble /
/// picker as Evolution and Story (alone: its own text; with others: a row).
///
/// Matches waiting on the opponent stay out of the callout (they can wait for
/// days) and live in the "+" sheet's Matches tab instead.
List<AvatarEvent> pvpAvatarEvents(List<PvpMatch> matches) {
  return [
    for (final m in matches)
      if (m.needsPlayer)
        AvatarEvent(
          kind: AvatarEventKind.pvp,
          id: m.opponent.userId,
          opponent: m.opponent,
          needsPlayer: true,
          title: m.name.toUpperCase(),
          subtitle: _subtitle(m),
          calloutLabel: _callout(m),
        ),
  ];
}

String _subtitle(PvpMatch m) {
  return m.relation.state == PvpRelationState.challengeReceived
      ? 'Challenged you'
      : 'Your turn';
}

String _callout(PvpMatch m) {
  return m.relation.state == PvpRelationState.challengeReceived
      ? '${m.name}\nchallenged you'
      : 'Your turn\nvs ${m.name}';
}
