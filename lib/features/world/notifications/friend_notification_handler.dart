import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/router/router_config.dart' as app_router;
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/features/notifications/services/notification_handler.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/services/friends/local_friend_actions.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/widgets/noa_avatar.dart';

/// Handles social / friend-related notification variants:
/// [FriendRequestVariant] — shows the accept/reject bottom sheet.
/// [FriendAcceptedVariant] — marks read and patches cached discover list.
/// [FriendRejectedVariant] — marks read only.
class FriendNotificationHandler implements NotificationHandler {
  final Ref _ref;
  final _log = Logger('FriendNotificationHandler');

  FriendNotificationHandler(this._ref);

  @override
  bool canHandle(NotificationVariant variant) {
    return variant is FriendRequestVariant ||
        variant is FriendAcceptedVariant ||
        variant is FriendRejectedVariant;
  }

  @override
  Future<bool> handle(
    InboxNotification notification,
    NotificationVariant variant, {
    BuildContext? context,
  }) async {
    return switch (variant) {
      final FriendRequestVariant v => _handleRequest(
        notification,
        v,
        context: context,
      ),
      final FriendAcceptedVariant v => _handleAccepted(notification, v),
      final FriendRejectedVariant v => _handleRejected(notification, v),
      _ => false,
    };
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  /// Dismisses (marks read on server) and removes from the home stack.
  Future<bool> _markReadAndDismiss(InboxNotification n) async {
    await acknowledgeInboxNotification(_ref, n);
    return true;
  }

  // ---------------------------------------------------------------------------
  // Incoming friend request — show accept/reject sheet
  // ---------------------------------------------------------------------------

  Future<bool> _handleRequest(
    InboxNotification n,
    FriendRequestVariant v, {
    BuildContext? context,
  }) async {
    if (v.senderId.trim().isNotEmpty) {
      FriendRelationshipApplier.apply(
        _ref,
        userId: v.senderId,
        status: FriendRequestStatus.pendingReceived,
        displayName: v.senderName,
        friendRequestId: v.requestId,
        avatar: v.senderAvatar,
        avatarId: v.senderAvatarId,
        avatarVersion: v.senderAvatarVersion,
      );
    }
    var sheetContext = context;
    if (sheetContext == null || !sheetContext.mounted) {
      sheetContext = await _waitForRootContext();
    }
    if (sheetContext == null || !sheetContext.mounted) {
      _log.warning('FriendRequest handler: no BuildContext available');
      LocalNotification.showInfo(
        InteractionConstants.friendRequestSavedOpenNotifications,
      );
      return false;
    }
    await showModalBottomSheet<void>(
      // ignore: use_build_context_synchronously
      context: sheetContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FriendRequestSheet(
        notification: n,
        requestId: v.requestId,
        senderId: v.senderId,
        senderName: v.senderName,
        senderAvatar: v.senderAvatar,
        senderAvatarId: v.senderAvatarId,
        senderAvatarVersion: v.senderAvatarVersion,
        ref: _ref,
      ),
    );
    return true;
  }

  // ---------------------------------------------------------------------------
  // Friend accepted — refresh friends list
  // ---------------------------------------------------------------------------

  Future<bool> _handleRejected(
    InboxNotification n,
    FriendRejectedVariant v,
  ) async {
    await _markReadAndDismiss(n);
    FriendRelationshipApplier.applyFromPayload(_ref, {
      'type': 'friend_request_rejected',
      'category': 'social',
      'data': {'requestId': v.requestId},
    });
    return true;
  }

  Future<bool> _handleAccepted(
    InboxNotification n,
    FriendAcceptedVariant v,
  ) async {
    await _markReadAndDismiss(n);
    if (v.friendId.isNotEmpty) {
      FriendRelationshipApplier.apply(
        _ref,
        userId: v.friendId,
        status: FriendRequestStatus.friends,
        friendRequestId: v.requestId,
        clearRequestId: true,
        avatar: v.friendAvatar,
        avatarId: v.friendAvatarId,
        avatarVersion: v.friendAvatarVersion,
      );
    }
    return true;
  }

  Future<BuildContext?> _waitForRootContext({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final ctx = app_router.RouterConfig.rootNavigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        return ctx;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return app_router.RouterConfig.rootNavigatorKey.currentContext;
  }
}

// ---------------------------------------------------------------------------
// Friend Request Bottom Sheet
// (public so notifications inbox sheet can reuse it)
// ---------------------------------------------------------------------------

class FriendRequestSheet extends StatefulWidget {
  final InboxNotification notification;
  final String requestId;
  final String? senderId;
  final String? senderName;
  final String? senderAvatar;
  final String? senderAvatarId;
  final int? senderAvatarVersion;
  final Ref ref;

  const FriendRequestSheet({
    required this.notification,
    required this.requestId,
    required this.ref,
    this.senderId,
    this.senderName,
    this.senderAvatar,
    this.senderAvatarId,
    this.senderAvatarVersion,
    super.key,
  });

  @override
  State<FriendRequestSheet> createState() => _FriendRequestSheetState();
}

class _FriendRequestSheetState extends State<FriendRequestSheet> {
  bool _loading = false;

  Future<void> _act(bool accept) async {
    setState(() => _loading = true);
    try {
      final service = widget.ref.read(friendServiceProvider);
      if (accept) {
        LocalFriendActions.noteAccepted(widget.requestId);
        await service.acceptFriendRequest(widget.requestId);
        final senderId = widget.senderId?.trim() ?? '';
        if (senderId.isNotEmpty) {
          FriendRelationshipApplier.apply(
            widget.ref,
            userId: senderId,
            status: FriendRequestStatus.friends,
            friendRequestId: widget.requestId,
            clearRequestId: true,
            avatar: widget.senderAvatar,
            avatarId: widget.senderAvatarId,
            avatarVersion: widget.senderAvatarVersion,
          );
        }
      } else {
        await service.rejectFriendRequest(widget.requestId);
        final senderId = widget.senderId?.trim() ?? '';
        if (senderId.isNotEmpty) {
          FriendRelationshipApplier.apply(
            widget.ref,
            userId: senderId,
            status: FriendRequestStatus.none,
            friendRequestId: widget.requestId,
            clearRequestId: true,
          );
        }
      }
      localDismissInboxFriendRequestId(widget.ref, widget.requestId);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        LocalNotification.showError(
          accept ? 'Could not accept request' : 'Could not reject request',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final senderName = widget.senderName ?? 'User';

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceCardLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.textPrimaryLight.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),
          _FriendRequestSenderPortrait(
            avatarUrl: widget.senderAvatar,
            avatarId: widget.senderAvatarId,
            avatarVersion: widget.senderAvatarVersion,
          ),
          const SizedBox(height: 12),
          Text(
            'Friend Request',
            style: WorldTheme.friendNotificationTitle(context),
          ),
          const SizedBox(height: 8),
          Text(
            '$senderName wants to be your friend.',
            textAlign: TextAlign.center,
            style: WorldTheme.friendNotificationBody(context),
          ),
          const SizedBox(height: 24),
          if (_loading)
            const CircularProgressIndicator()
          else
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimaryLight,
                        side: BorderSide(
                          color: AppColors.textPrimaryLight.withValues(
                            alpha: 0.18,
                          ),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () => _act(false),
                      child: const Text('Reject'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textOnPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      onPressed: () => _act(true),
                      child: const Text('Accept'),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _FriendRequestSenderPortrait extends StatelessWidget {
  const _FriendRequestSenderPortrait({
    this.avatarUrl,
    this.avatarId,
    this.avatarVersion,
  });

  final String? avatarUrl;
  final String? avatarId;
  final int? avatarVersion;

  static const double _size = 64;

  @override
  Widget build(BuildContext context) {
    final url = avatarUrl?.trim() ?? '';
    // A real URL with no `avatarId` still shows the photo: key it by the
    // URL's path (signed query strings change per push), never the embryo.
    final cacheKey =
        buildAvatarCacheKey(avatarId, avatarVersion) ??
        (url.isEmpty ? null : 'url:${Uri.tryParse(url)?.path ?? url}');
    if (url.isNotEmpty && cacheKey != null && cacheKey.isNotEmpty) {
      return NoaAvatar(
        url: url,
        cacheKey: cacheKey,
        size: _size,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(_size * 0.18),
      );
    }
    return Image.asset(
      AvatarConstants.embryoAsset(AvatarConstants.maxEmbryoStageAssetIndex),
      width: _size,
      height: _size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      errorBuilder: (_, _, _) =>
          const Icon(Icons.person_add, color: WorldTheme.acceptGreen, size: 40),
    );
  }
}
