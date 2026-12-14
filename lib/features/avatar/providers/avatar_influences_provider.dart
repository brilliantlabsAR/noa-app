import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/models/game/avatar_influences.dart';

/// What shapes the player's avatar, for the Attributes page. Re-read on
/// every open, like My NPCs; a failure hides the section.
final avatarInfluencesProvider = FutureProvider.autoDispose<AvatarInfluences>(
  (ref) => ref.watch(gameRepositoryProvider).fetchAvatarInfluences(),
);
