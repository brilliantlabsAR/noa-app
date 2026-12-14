import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/features/posts/models/post_models.dart';

final _log = Logger('PostsPortraits');

/// A person's full-size avatar for the big portrait in a post or chat
/// (posts and DMs carry only a 128 px one; the profile card fetches the
/// same picture). [cacheKey] is never the 128 px picture's key. Someone not
/// hatched yet has no avatar: [embryoAsset] is their embryo at their step,
/// as on the map (posts and DMs do not say the step).
typedef PostsPortrait = ({String? url, String? cacheKey, String? embryoAsset});

/// Full-size avatars by user id, fetched once per app run (user scoped).
/// A user the server does not show (404 / 403) is remembered as "none";
/// other failures (offline) are tried again next time.
class PostsPortraitsNotifier extends Notifier<Map<String, PostsPortrait?>> {
  final Set<String> _loading = {};

  @override
  Map<String, PostsPortrait?> build() => const {};

  /// The full-size avatar for [who] when known; otherwise starts fetching
  /// it (watchers repaint when it lands) and returns null.
  PostsPortrait? portraitFor(PostAuthor? who) {
    final id = who?.userId ?? '';
    if (id.isEmpty) {
      return null;
    }
    if (state.containsKey(id)) {
      return state[id];
    }
    if (_loading.add(id)) {
      unawaited(_load(id));
    }
    return null;
  }

  /// The embryo for [who] when they have no avatar yet: from the post or
  /// DM itself, else looked up once (the row repaints when it lands); null
  /// for anyone with an avatar.
  String? embryoFor(PostAuthor who) {
    if ((who.avatarUrl?.trim() ?? '').isNotEmpty) {
      return null;
    }
    // The server says the step: no lookup needed.
    if (who.genesisCompleted != null) {
      return who.embryoAsset;
    }
    return portraitFor(who)?.embryoAsset;
  }

  Future<void> _load(String userId) async {
    PostsPortrait? portrait;
    var remember = true;
    try {
      final user = await ref
          .read(friendsRepositoryProvider)
          .fetchDiscoverUser(userId);
      final url = user.avatar?.trim() ?? '';
      final key = user.avatarCacheKey ?? postAvatarCacheKey(userId, url) ?? '';
      if (url.isNotEmpty && key.isNotEmpty) {
        portrait = (url: url, cacheKey: '$key:portrait', embryoAsset: null);
      } else if (url.isEmpty && !user.isGenesisCompleted) {
        portrait = (
          url: null,
          cacheKey: null,
          embryoAsset: AvatarConstants.embryoAsset(user.genesisOnboardingStep),
        );
      }
    } catch (e) {
      final status = e is ApiException ? e.statusCode : null;
      // Gone or hidden: remember. Offline / server error: try again later.
      remember = status == 404 || status == 403;
      _log.fine('[POSTS] full avatar for $userId not loaded: $e');
    } finally {
      _loading.remove(userId);
    }
    if (ref.mounted && remember) {
      state = {...state, userId: portrait};
    }
  }
}

final postsPortraitsProvider =
    NotifierProvider<PostsPortraitsNotifier, Map<String, PostsPortrait?>>(
      PostsPortraitsNotifier.new,
    );
