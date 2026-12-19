import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/circles/providers/circle_provider.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/world/providers/friend_extras_provider.dart';

/// Friends tab has something for the player: a friend request to answer,
/// or a match waiting on them (their turn, a challenge, a result to see).
final playHubFriendsPendingProvider = Provider<bool>((ref) {
  final received = ref.watch(
    friendExtrasProvider.select((e) => e.value?.received.length ?? 0),
  );
  if (received > 0) {
    return true;
  }
  return ref.watch(pvpMatchesProvider).any((m) => m.needsPlayer);
});

/// Chats tab: an unread message from a friend.
final playHubChatsPendingProvider = Provider<bool>(
  (ref) => ref.watch(dmUnreadTotalProvider) > 0,
);

/// Connections tab has something new: the circle waiting on the player, an
/// unread advice summary or a connection waiting on the player. A new daily
/// chapter is not here: it waits in the callout over the avatar. A failed or
/// pending read counts as nothing (no dot on a guess). Game features off:
/// no dot, and the lists behind it are not fetched.
final playHubConnectionsPendingProvider = Provider<bool>((ref) {
  if (!ref.watch(appStateManagerProvider.select((s) => s.gameMode))) {
    return false;
  }
  if (ref.watch(playHubCirclePendingProvider)) {
    return true;
  }
  final advice = ref.watch(adviceSummaryListProvider).value ?? const [];
  if (advice.any((s) => !s.read)) {
    return true;
  }
  final connections = ref.watch(storyConnectionListProvider).value ?? const [];
  return connections.any((c) => c.needsPlayer);
});

/// The circle (top of Connections) has something: an open invite, new
/// replies or a story, this week's answer still owed, or the choice to keep
/// going.
final playHubCirclePendingProvider = Provider<bool>(
  (ref) => ref.watch(circleBadgeProvider).value?.needsPlayer ?? false,
);

/// The dot on People: anything in the hub waiting on the player.
final playHubPendingProvider = Provider<bool>(
  (ref) =>
      ref.watch(playHubFriendsPendingProvider) ||
      ref.watch(playHubChatsPendingProvider) ||
      ref.watch(playHubConnectionsPendingProvider),
);
