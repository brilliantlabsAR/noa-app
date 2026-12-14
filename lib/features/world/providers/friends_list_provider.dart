import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/friend_search_user.dart';

final _log = Logger('FriendsListNotifier');

/// The player's accepted friends (`GET /api/friends/`), without the player.
/// Shared by the Play hub, PvP matches, map search and the NPC picker.
/// Kept alive; [FriendsListNotifier.reload] after a friend change.
final friendsListProvider =
    AsyncNotifierProvider<FriendsListNotifier, List<FriendSearchUser>>(
      FriendsListNotifier.new,
    );

class FriendsListNotifier extends AsyncNotifier<List<FriendSearchUser>> {
  @override
  Future<List<FriendSearchUser>> build() async {
    ref.keepAlive();
    return _fetch();
  }

  Future<void> reload() async {
    state = await AsyncValue.guard(_fetch);
  }

  Future<List<FriendSearchUser>> _fetch() async {
    final me = ref.read(userIdProvider)?.trim() ?? '';
    try {
      final friends = await ref.read(friendsRepositoryProvider).fetchFriends();
      return [
        for (final f in friends)
          if (me.isEmpty || f.userId != me) f,
      ];
    } catch (e, st) {
      _log.warning('friends list fetch failed: $e', e, st);
      rethrow;
    }
  }
}
