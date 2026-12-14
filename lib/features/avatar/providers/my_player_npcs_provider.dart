import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/models/game/player_npc_summary.dart';

/// The NPCs the player created, for the Attributes page. Re-read on every
/// open; invalidate after a create so the new one shows at once.
final myPlayerNpcsProvider = FutureProvider.autoDispose<List<PlayerNpcSummary>>(
  (ref) => ref.watch(gameRepositoryProvider).fetchMyPlayerNpcs(),
);
