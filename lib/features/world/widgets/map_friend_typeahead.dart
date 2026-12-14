import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/widgets/base_container.dart';
import 'package:noa/widgets/local_notification_overlay.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/world/theme/world_theme.dart';

/// Shows live friend-search results in a scrollable list above the chat input.
///
/// Each row has a highlighted username and a "+ Add" button that calls
/// [FriendService.sendFriendRequest].
class MapFriendTypeahead extends ConsumerStatefulWidget {
  final String query;
  final List<FriendSearchUser> suggestions;
  final VoidCallback? onRequestDismiss;

  /// Called when the user taps a row — opens the [FriendProfileOverlay].
  /// The action buttons in the trailing area handle social actions directly
  /// and do NOT fire this callback.
  final void Function(FriendSearchUser user)? onUserTap;

  /// Fixed row above the list (the pile list's "N people here" title).
  final Widget? header;

  /// Last row of the list (loading / retry while more pages come in).
  final Widget? footer;

  /// The list was scrolled close to its end: time to load the next page.
  final VoidCallback? onNearEnd;

  /// Overrides the search spinner for lists that are not search results.
  final bool? loading;

  final double maxHeight;

  const MapFriendTypeahead({
    super.key,
    required this.query,
    required this.suggestions,
    this.onRequestDismiss,
    this.onUserTap,
    this.header,
    this.footer,
    this.onNearEnd,
    this.loading,
    this.maxHeight = 220,
  });

  @override
  ConsumerState<MapFriendTypeahead> createState() => _MapFriendTypeaheadState();
}

class _MapFriendTypeaheadState extends ConsumerState<MapFriendTypeahead> {
  final ScrollController _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  void _onScroll() {
    final onNearEnd = widget.onNearEnd;
    if (onNearEnd == null || !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    if (position.pixels >= position.maxScrollExtent - 80) {
      onNearEnd();
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final searchState = ref.watch(mapSearchProvider);
    final query = widget.query;
    final suggestions = widget.suggestions;
    // Local friend matches show while the server search runs; spinner only
    // when there is nothing to show yet.
    final isLoading =
        widget.loading ?? (searchState.isLoading && suggestions.isEmpty);
    final header = widget.header;
    final footer = widget.footer;

    return BaseContainer(
      variant: BaseContainerVariant.standard,
      elevation: BaseContainerElevation.medium,
      backgroundColor: WorldTheme.typeaheadBackground(context),
      borderColor: Colors.transparent,
      borderWidth: 0,
      padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?header,
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: widget.maxHeight),
            child: isLoading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Colors.white,
                          ),
                        ),
                      ),
                    ),
                  )
                : suggestions.isEmpty
                ? (query.trim().isEmpty
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.person_search,
                                color: AppColors.textSecondary(context),
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'No users found for "$query"',
                                  maxLines: 5,
                                  overflow: TextOverflow.ellipsis,
                                  style: WorldTheme.typeaheadEmptyMessage(
                                    context,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ))
                : ListView.builder(
                    controller: _scroll,
                    shrinkWrap: true,
                    padding: EdgeInsets.zero,
                    itemCount: suggestions.length + (footer == null ? 0 : 1),
                    itemBuilder: (context, index) {
                      if (index >= suggestions.length) {
                        return footer!;
                      }
                      final user = suggestions[index];
                      return _FriendRow(
                        key: ValueKey(user.userId),
                        index: index,
                        user: user,
                        query: query,
                        onTap: widget.onUserTap != null
                            ? () => widget.onUserTap!(user)
                            : null,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------------------
// Per-row widget — manages its own request state.
// --------------------------------------------------------------------------

// Row-local action state while a friend action is in flight.
enum _RowAction { idle, loading }

class _FriendRow extends ConsumerStatefulWidget {
  final int index;
  final FriendSearchUser user;
  final String query;

  /// Called when the row body is tapped — opens the profile overlay.
  /// Null → row is not tappable (fallback behaviour).
  final VoidCallback? onTap;

  const _FriendRow({
    super.key,
    required this.index,
    required this.user,
    required this.query,
    this.onTap,
  });

  @override
  ConsumerState<_FriendRow> createState() => _FriendRowState();
}

class _FriendRowState extends ConsumerState<_FriendRow> {
  _RowAction _action = _RowAction.idle;

  Future<void> _sendRequest() async {
    if (_action != _RowAction.idle) {
      return;
    }
    setState(() => _action = _RowAction.loading);
    try {
      await ref
          .read(friendServiceProvider)
          .sendFriendRequest(widget.user.userId);
      FriendRelationshipApplier.apply(
        ref,
        userId: widget.user.userId,
        status: FriendRequestStatus.pendingSent,
      );
      if (mounted) {
        setState(() => _action = _RowAction.idle);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _action = _RowAction.idle);
        LocalNotification.showError(friendRequestFailureMessage(e));
      }
    }
  }

  /// Resolves the friend-request id for this row. The discover/search API does
  /// not include it, so fall back to the inbox (FCM rows carry it), then to a
  /// single-user re-fetch as a last resort.
  Future<String?> _resolveRequestId() async {
    final known = widget.user.friendRequestId?.trim();
    if (known != null && known.isNotEmpty) {
      return known;
    }
    final fromInbox = resolveFriendRequestIdFromInbox(ref, widget.user.userId);
    if (fromInbox != null && fromInbox.isNotEmpty) {
      return fromInbox;
    }
    try {
      final user = await ref
          .read(friendServiceProvider)
          .fetchDiscoverUser(widget.user.userId);
      final id = user.friendRequestId?.trim();
      if (id != null && id.isNotEmpty) {
        return id;
      }
    } catch (_) {
      // fall through to null
    }
    return null;
  }

  Future<void> _respondToRequest({required bool accept}) async {
    if (_action != _RowAction.idle) {
      return;
    }
    setState(() => _action = _RowAction.loading);
    try {
      final requestId = await _resolveRequestId();
      if (requestId == null || requestId.isEmpty) {
        throw StateError('Missing friend request id');
      }
      final service = ref.read(friendServiceProvider);
      if (accept) {
        await service.acceptFriendRequest(requestId);
      } else {
        await service.rejectFriendRequest(requestId);
      }
      final newStatus = accept
          ? FriendRequestStatus.friends
          : FriendRequestStatus.none;
      FriendRelationshipApplier.apply(
        ref,
        userId: widget.user.userId,
        status: newStatus,
        friendRequestId: requestId,
        clearRequestId: true,
      );
      // Keep inbox in sync with Accept/Reject outside the notification list.
      localDismissInboxFriendRequestId(ref, requestId);
      if (mounted) {
        setState(() => _action = _RowAction.idle);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _action = _RowAction.idle);
        LocalNotification.showError(
          accept
              ? 'Could not accept friend request'
              : 'Could not reject friend request',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user.displayName;

    // Row tap always opens the profile overlay — social actions are in the
    // trailing buttons only and use their own GestureDetector so they do not
    // bubble up to this InkWell.
    return InkWell(
      onTap: widget.onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            WorldDiscoverRowAvatar(
              isGenesisCompleted: widget.user.isGenesisCompleted,
              genesisOnboardingStep: widget.user.genesisOnboardingStep,
              avatarUrl: widget.user.avatar,
              avatarId: widget.user.avatarId,
              avatarVersion: widget.user.avatarVersion,
              userId: widget.user.userId,
              isNpc: widget.user.isNpc,
              npcSlug: npcMapAvatarSlug(
                avatarName: widget.user.avatarName,
                username: widget.user.username,
                userId: widget.user.userId,
              ),
            ),
            const SizedBox(width: 8),
            // Number and name share one baseline: the bold highlighted span
            // made the name line taller and sit lower than the number.
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    '${widget.index + 1}.',
                    style: WorldTheme.typeaheadRowIndex(context),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _HighlightedName(name: name, query: widget.query),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _buildTrailing(),
          ],
        ),
      ),
    );
  }

  Widget _buildTrailing() {
    // Show spinner while an action is in flight.
    if (_action == _RowAction.loading) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
        ),
      );
    }

    switch (widget.user.relationship) {
      case FriendRequestStatus.none:
        // Add Friend
        return GestureDetector(
          onTap: _sendRequest,
          child: const Icon(Icons.person_add, color: Colors.white, size: 20),
        );

      case FriendRequestStatus.pendingSent:
        // Request Sent — disabled
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.schedule,
              color: AppColors.textSecondary(context),
              size: 16,
            ),
            const SizedBox(width: 4),
            Text('Sent', style: WorldTheme.typeaheadStatusLabel(context)),
          ],
        );

      case FriendRequestStatus.pendingReceived:
        // Reject + Accept — both active (mirrors the notification sheet).
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => _respondToRequest(accept: false),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.redAccent),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Reject',
                  style: WorldTheme.typeaheadStatusLabel(context),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => _respondToRequest(accept: true),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: WorldTheme.acceptGreen,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Accept',
                  style: WorldTheme.typeaheadAcceptLabel(context),
                ),
              ),
            ),
          ],
        );

      case FriendRequestStatus.friends:
        // Already friends — disabled
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle,
              color: AppColors.textSecondary(context),
              size: 16,
            ),
            const SizedBox(width: 4),
            Text('Friends', style: WorldTheme.typeaheadStatusLabel(context)),
          ],
        );
    }
  }
}

// --------------------------------------------------------------------------
// Highlighted name
// --------------------------------------------------------------------------

class _HighlightedName extends StatelessWidget {
  final String name;
  final String query;

  const _HighlightedName({required this.name, required this.query});

  @override
  Widget build(BuildContext context) {
    final q = query.trim();
    if (q.isEmpty) {
      return Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: WorldTheme.typeaheadRowName(context),
      );
    }

    final lowerName = name.toLowerCase();
    final lowerQuery = q.toLowerCase();
    final matchIndex = lowerName.indexOf(lowerQuery);

    if (matchIndex < 0) {
      return Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: WorldTheme.typeaheadRowName(context),
      );
    }

    final before = name.substring(0, matchIndex);
    final match = name.substring(matchIndex, matchIndex + q.length);
    final after = name.substring(matchIndex + q.length);

    // Text.rich (not RichText) so the system text scale matches the plain
    // name and the number.
    return Text.rich(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      TextSpan(
        style: WorldTheme.typeaheadRowName(context),
        children: [
          TextSpan(text: before),
          TextSpan(
            text: match,
            style: WorldTheme.typeaheadNameHighlight(context),
          ),
          TextSpan(text: after),
        ],
      ),
    );
  }
}
