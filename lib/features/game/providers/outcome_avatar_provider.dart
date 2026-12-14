import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'outcome_avatar_provider.g.dart';

/// Controls which avatar [InteractiveAvatarDisplay] shows during the
/// victory / defeat outcome screen.
///
/// false (default) = opponent avatar
/// true            = player avatar
///
/// Set to `true` by [EncounterOutcomeWidget] at the right moment
/// (_exitBadge when no NPC line, or _onNpcLineTypingComplete otherwise).
/// Reset to `false` in [EncounterOutcomeWidget.dispose].
@riverpod
class OutcomeShowPlayer extends _$OutcomeShowPlayer {
  @override
  bool build() {
    return false;
  }

  void showPlayer() {
    state = true;
  }

  void showOpponent() {
    state = false;
  }
}
