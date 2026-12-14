import 'package:material_ui/material_ui.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/app_typography.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/pvp_relation.dart';

/// What a friend row says about the match with that friend.
class PlayHubMatchStatus {
  const PlayHubMatchStatus._(this.line, this.chip, this._style);

  /// No live match — the row offers a challenge.
  static const idle = PlayHubMatchStatus._(
    null,
    'Challenge',
    _ChipStyle.primary,
  );

  /// Search rows: someone the player can add.
  static const addFriend = PlayHubMatchStatus._(
    null,
    'Add',
    _ChipStyle.primary,
  );
  static const requestSent = PlayHubMatchStatus._(
    'Request sent',
    'Sent',
    _ChipStyle.muted,
  );
  static const requestReceived = PlayHubMatchStatus._(
    'Sent you a request',
    'Pending',
    _ChipStyle.muted,
  );
  static const friends = PlayHubMatchStatus._(null, 'Friend', _ChipStyle.muted);

  /// Requests section: someone asked to be friends.
  static const acceptRequest = PlayHubMatchStatus._(
    'Wants to be friends',
    'Accept',
    _ChipStyle.primary,
  );

  /// Requests section: the player asked; the chip withdraws it.
  static const cancelRequest = PlayHubMatchStatus._(
    'Request sent',
    'Cancel',
    _ChipStyle.muted,
  );
  static const blocked = PlayHubMatchStatus._(
    'Blocked',
    'Unblock',
    _ChipStyle.primary,
  );
  static const sending = PlayHubMatchStatus._(null, '…', _ChipStyle.muted);

  factory PlayHubMatchStatus.ofFriendship(FriendRequestStatus status) {
    return switch (status) {
      FriendRequestStatus.none => addFriend,
      FriendRequestStatus.pendingSent => requestSent,
      FriendRequestStatus.pendingReceived => requestReceived,
      FriendRequestStatus.friends => friends,
    };
  }

  factory PlayHubMatchStatus.of(PvpRelation? relation) {
    return switch (relation?.state) {
      PvpRelationState.yourTurn => const PlayHubMatchStatus._(
        'Your turn',
        'Play',
        _ChipStyle.alert,
      ),
      PvpRelationState.challengeReceived => const PlayHubMatchStatus._(
        'Challenged you',
        'Respond',
        _ChipStyle.alert,
      ),
      PvpRelationState.waiting => const PlayHubMatchStatus._(
        'Waiting for their move',
        'Waiting',
        _ChipStyle.muted,
      ),
      PvpRelationState.challengeSent => const PlayHubMatchStatus._(
        'Waiting for them to accept',
        'Sent',
        _ChipStyle.muted,
      ),
      PvpRelationState.resultUnseen => const PlayHubMatchStatus._(
        'Match finished',
        'Result',
        _ChipStyle.alert,
      ),
      PvpRelationState.none || null => idle,
    };
  }

  /// Second line under the name; null when there is no match.
  final String? line;
  final String chip;
  final _ChipStyle _style;

  bool get isAlert => _style == _ChipStyle.alert;
}

enum _ChipStyle { primary, alert, muted }

/// Island row: friend avatar, name, match line and
/// an action chip (red when a match waits on the player).
class PlayHubFriendRow extends StatelessWidget {
  const PlayHubFriendRow({
    super.key,
    required this.friend,
    required this.status,
    required this.onTap,
    this.secondaryLabel,
    this.onSecondary,
    this.onChipTap,
  });

  final FriendSearchUser friend;
  final PlayHubMatchStatus status;
  final VoidCallback onTap;

  /// Optional compact ✕ chip before the main one (e.g. Decline beside
  /// Accept); [secondaryLabel] is its screen-reader label.
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// When set, the main chip is its own button (a friend row: the row opens
  /// the friend's card, Challenge starts a challenge); otherwise the chip is
  /// part of the row tap.
  final VoidCallback? onChipTap;

  static const double avatarSize = 44;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '${friend.displayName}. ${status.line ?? status.chip}',
      child: Material(
        color: AppColors.islandSurface(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(
            color: AppColors.overlayBubbleBorder,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            child: Row(
              children: [
                _avatar(),
                const SizedBox(width: 12),
                Expanded(child: _texts(context)),
                const SizedBox(width: 8),
                if (secondaryLabel != null) ...[
                  Semantics(
                    button: true,
                    label: secondaryLabel,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onSecondary,
                      child: const _TapArea(
                        child: _Chip(label: '✕', style: _ChipStyle.muted),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                if (onChipTap == null)
                  _Chip(label: status.chip, style: status._style)
                else
                  Semantics(
                    button: true,
                    label: status.chip,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onChipTap,
                      child: _TapArea(
                        child: _Chip(label: status.chip, style: status._style),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _avatar() {
    return WorldDiscoverRowAvatar(
      isGenesisCompleted: friend.isGenesisCompleted,
      genesisOnboardingStep: friend.genesisOnboardingStep,
      avatarUrl: friend.avatar,
      avatarId: friend.avatarId,
      avatarVersion: friend.avatarVersion,
      userId: friend.userId,
      isNpc: friend.isNpc,
      npcSlug: npcMapAvatarSlug(
        avatarName: friend.avatarName,
        username: friend.username,
        userId: friend.userId,
      ),
      size: avatarSize,
    );
  }

  Widget _texts(BuildContext context) {
    final line = status.line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          friend.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTypography.body(
            context,
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary(context),
          ),
        ),
        if (line != null) ...[
          const SizedBox(height: 2),
          // What the row is about ("Wants to be friends"): never cut off.
          Text(
            line,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.bodySmall(
              context,
              color: status.isAlert
                  ? AppColors.accent
                  : AppColors.textSecondary(context),
            ),
          ),
        ],
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.style});

  final String label;
  final _ChipStyle style;

  @override
  Widget build(BuildContext context) {
    final (fill, text) = switch (style) {
      _ChipStyle.primary => (AppColors.primary, AppColors.textOnPrimary),
      _ChipStyle.alert => (AppColors.accent, AppColors.textOnPrimary),
      _ChipStyle.muted => (
        Colors.transparent,
        AppColors.textSecondary(context),
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(10),
        border: style == _ChipStyle.muted
            ? Border.all(color: AppColors.textSecondary(context), width: 1)
            : null,
      ),
      child: Text(
        label,
        style: AppTypography.body(
          context,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: text,
        ),
      ),
    );
  }
}

/// A chip is the only thing on the row that acts, so a finger gets at
/// least 44 px around it; a near miss would open the card instead.
class _TapArea extends StatelessWidget {
  const _TapArea({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
      child: Align(widthFactor: 1, heightFactor: 1, child: child),
    );
  }
}
