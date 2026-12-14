import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/providers/posts_halo_cards_provider.dart';

final _log = Logger('PostsLive');

/// Applies a Posts & Chat app-message (socket or push, `category: posts`)
/// to the map, the open thread / chat and the chats list, and puts
/// `halo_text` on Halo when `halo` is true. Returns true when the visible
/// toast should be skipped (the person is already looking at it).
bool applyPostsAppMessage(Ref ref, String type, Map<String, dynamic> flat) {
  try {
    switch (type) {
      case PostsFcmTypes.postNew:
        final post = Post.fromJson(_obj(flat['post']));
        if (post != null) {
          ref.read(postsGridProvider.notifier).addPost(post);
        }
        return true;
      case PostsFcmTypes.postReply:
        final post = Post.fromJson(_obj(flat['post']));
        final reply = PostReply.fromJson(_obj(flat['reply']));
        if (post != null) {
          ref.read(postsGridProvider.notifier).applyPost(post);
        }
        final open = ref.read(postThreadProvider);
        final looking =
            reply != null &&
            open != null &&
            open.postId == reply.postId &&
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        if (reply != null) {
          ref.read(postThreadProvider.notifier).applyLiveReply(post, reply);
        }
        _halo(ref, flat);
        return looking;
      case PostsFcmTypes.postExpired:
        // Any reason (expired, deleted, hidden by moderation): it leaves
        // the map and the open thread.
        final id = flat['post_id']?.toString() ?? '';
        final reason = flat['reason']?.toString() ?? 'expired';
        if (id.isNotEmpty) {
          ref.read(postsGridProvider.notifier).removePost(id);
          ref
              .read(postThreadProvider.notifier)
              .markGone(id, removed: reason != 'expired');
        }
        return true;
      case PostsFcmTypes.postDaily:
        _halo(ref, flat);
        return false;
      case PostsFcmTypes.dm:
        final dm = DirectMessage.fromJson(_obj(flat['dm']));
        var looking = false;
        if (dm != null) {
          looking = ref.read(dmChatProvider.notifier).applyIncoming(dm);
          ref
              .read(dmThreadsProvider.notifier)
              .applyMessage(dm, otherUserId: dm.fromUserId);
          if (looking) {
            ref.read(dmThreadsProvider.notifier).markRead(dm.fromUserId);
          }
        }
        _halo(ref, flat);
        return looking;
      case PostsFcmTypes.dmRead:
        final ids = flat['dm_ids'];
        final at =
            DateTime.tryParse(flat['read_at']?.toString() ?? '') ??
            DateTime.now();
        final list = ids is List
            ? ids
            : (ids is String && ids.startsWith('[')
                  ? (jsonDecode(ids) as List)
                  : const []);
        ref.read(dmChatProvider.notifier).applyRead({
          for (final i in list) i.toString(),
        }, at);
        return true;
    }
  } catch (e, st) {
    // A side effect of a message: never let it break the routing.
    _log.warning('[POSTS] $type not applied', e, st);
  }
  return false;
}

/// A push tap: the thread of the reply / daily post, or the DM chat.
void openPostsFromTap(Ref ref, String type, Map<String, dynamic> flat) {
  final controller = ref.read(postsTalkControllerProvider.notifier);
  switch (type) {
    case PostsFcmTypes.postReply:
    case PostsFcmTypes.postDaily:
    case PostsFcmTypes.postNew:
      final post = Post.fromJson(_obj(flat['post']));
      if (post != null) {
        controller.openPost(post);
        return;
      }
      // The post did not parse (trimmed push): open it by id.
      final reply = _obj(flat['reply']);
      final id = reply is Map
          ? reply['post_id']?.toString() ?? ''
          : flat['post_id']?.toString() ?? '';
      if (id.isNotEmpty) {
        controller.openPostById(id);
      }
    case PostsFcmTypes.dm:
      final dm = DirectMessage.fromJson(_obj(flat['dm']));
      if (dm != null && dm.fromUserId.isNotEmpty) {
        controller.openDm(
          PostAuthor(
            userId: dm.fromUserId,
            name: dm.fromName,
            avatarUrl: dm.fromAvatarUrl,
            isFriend: true,
          ),
        );
      } else {
        controller.openChats();
      }
  }
}

void _halo(Ref ref, Map<String, dynamic> flat) {
  final halo = flat['halo'];
  if (halo != true && halo?.toString().toLowerCase() != 'true') {
    return;
  }
  final text = flat['halo_text']?.toString() ?? '';
  if (text.isNotEmpty) {
    ref.read(postsHaloCardsProvider).show(text);
  }
}

/// A nested object: a map over the socket, a JSON string over FCM.
Object? _obj(Object? value) {
  if (value is Map) {
    return value;
  }
  if (value is String && value.startsWith('{')) {
    try {
      return jsonDecode(value);
    } catch (_) {
      return null;
    }
  }
  return null;
}
