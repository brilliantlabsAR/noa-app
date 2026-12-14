import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/services/safety_service.dart';
import 'package:noa/widgets/components/base_context_menu.dart';
import 'package:noa/widgets/components/report_dialog.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('PostsMenus');

/// ⋯ / long-press on the open post: delete it (mine), or report it and
/// block its author.
Future<void> showPostMenu(
  BuildContext context,
  Ref ref,
  Post post,
  Offset at, {
  required VoidCallback onGone,
}) {
  return BaseContextMenu.show(
    context: context,
    position: at,
    items: [
      if (post.isMine)
        BaseContextMenuItem(
          label: 'Delete post',
          icon: Icons.delete_outline_rounded,
          isDestructive: true,
          onTap: () async {
            final ok = await ref.read(postThreadProvider.notifier).deletePost();
            if (ok) {
              LocalNotification.showSuccess('Post deleted');
              onGone();
            } else {
              LocalNotification.showError("Couldn't delete. Try again.");
            }
          },
        )
      else ...[
        BaseContextMenuItem(
          label: 'Report post',
          icon: Icons.flag_outlined,
          onTap: () async {
            final sent = await _report(
              context,
              ref,
              title: 'Report post',
              type: ReportTargetType.post,
              targetId: post.id,
              snapshot: ReportSnapshot(
                name: post.author.displayName,
                text: post.text,
              ),
            );
            if (sent) {
              ref.read(postsGridProvider.notifier).removePost(post.id);
              onGone();
            }
          },
        ),
        _blockItem(context, ref, post.author, onBlocked: onGone),
      ],
    ],
  );
}

/// Long-press on a reply in the open thread.
Future<void> showReplyMenu(
  BuildContext context,
  Ref ref,
  PostReply reply,
  Offset at, {
  required VoidCallback onBlocked,
}) {
  return BaseContextMenu.show(
    context: context,
    position: at,
    items: [
      if (reply.isMine)
        BaseContextMenuItem(
          label: 'Delete reply',
          icon: Icons.delete_outline_rounded,
          isDestructive: true,
          onTap: () async {
            final ok = await ref
                .read(postThreadProvider.notifier)
                .deleteReply(reply.id);
            if (!ok) {
              LocalNotification.showError("Couldn't delete. Try again.");
            }
          },
        )
      else ...[
        BaseContextMenuItem(
          label: 'Report reply',
          icon: Icons.flag_outlined,
          onTap: () async {
            final sent = await _report(
              context,
              ref,
              title: 'Report reply',
              type: ReportTargetType.postReply,
              targetId: reply.id,
              snapshot: ReportSnapshot(
                name: reply.author.displayName,
                text: reply.text,
              ),
            );
            if (sent) {
              ref.read(postThreadProvider.notifier).hideReply(reply.id);
            }
          },
        ),
        _blockItem(context, ref, reply.author, onBlocked: onBlocked),
      ],
    ],
  );
}

/// Long-press on a friend's DM: report it, or block them.
Future<void> showDmMenu(
  BuildContext context,
  Ref ref,
  DirectMessage dm,
  PostAuthor friend,
  Offset at, {
  required VoidCallback onBlocked,
}) {
  return BaseContextMenu.show(
    context: context,
    position: at,
    items: [
      BaseContextMenuItem(
        label: 'Report message',
        icon: Icons.flag_outlined,
        onTap: () async {
          final sent = await _report(
            context,
            ref,
            title: 'Report message',
            type: ReportTargetType.dm,
            targetId: dm.id,
            snapshot: ReportSnapshot(name: friend.displayName, text: dm.text),
          );
          if (sent) {
            ref.read(dmChatProvider.notifier).hideMessage(dm.id);
          }
        },
      ),
      _blockItem(context, ref, friend, onBlocked: onBlocked),
    ],
  );
}

BaseContextMenuItem _blockItem(
  BuildContext context,
  Ref ref,
  PostAuthor who, {
  required VoidCallback onBlocked,
}) {
  return BaseContextMenuItem(
    label: 'Block ${who.displayName}',
    icon: Icons.block_rounded,
    isDestructive: true,
    onTap: () async {
      try {
        await ref.read(safetyServiceProvider).block(who.userId);
      } catch (e) {
        _log.info('[POSTS] block failed: $e');
        LocalNotification.showError("Couldn't block. Try again.");
        return;
      }
      LocalNotification.showSuccess(
        "${who.displayName} is blocked. You won't see each other's posts "
        'or messages.',
      );
      // Their posts leave the map, their chat leaves Chats.
      ref.invalidate(dmThreadsProvider);
      await ref.read(postsGridProvider.notifier).reload(force: true);
      onBlocked();
    },
  );
}

/// The shared report dialog, then `POST /api/reports/`. True when sent.
Future<bool> _report(
  BuildContext context,
  Ref ref, {
  required String title,
  required ReportTargetType type,
  required String targetId,
  required ReportSnapshot snapshot,
}) async {
  if (!context.mounted) {
    return false;
  }
  final result = await ReportDialog.show(context, title: title);
  if (result == null) {
    return false;
  }
  try {
    await ref
        .read(safetyServiceProvider)
        .reportSocial(
          targetType: type,
          targetId: targetId,
          reason: result.reason,
          note: result.note,
          snapshot: snapshot,
        );
  } catch (e) {
    _log.info('[POSTS] report $type failed: $e');
    LocalNotification.showError(reportFailureMessage(e, target: type));
    return false;
  }
  LocalNotification.showSuccess("Thanks for reporting. It's hidden for you.");
  return true;
}
