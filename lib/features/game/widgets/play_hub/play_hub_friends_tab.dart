import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/rate_limit.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/theme/retro_animations.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/utils/user_search_ranking.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_friend_actions.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_friend_row.dart';
import 'package:noa/features/game/widgets/play_hub/play_hub_states.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/providers/friend_extras_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/users_discover_filter.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('PlayHubFriendsTab');

/// Everything about friends in one place: a search box on top, live matches
/// (the ones waiting on the player first), friend requests to answer, every
/// friend to challenge, requests the player sent, and blocked users.
/// Typing filters every section; from two characters it also looks up
/// people who are not friends yet, listed under "People" with an Add button.
///
/// Search state is local to the tab: the home map's typeahead has its own
/// notifier and the two must not clobber each other.
class PlayHubFriendsTab extends ConsumerStatefulWidget {
  const PlayHubFriendsTab({
    super.key,
    required this.onOpenFriend,
    required this.onChallenge,
    required this.onOpenMatch,
  });

  final ValueChanged<FriendSearchUser> onOpenFriend;
  final ValueChanged<FriendSearchUser> onChallenge;
  final ValueChanged<PvpMatch> onOpenMatch;

  static const Duration debounce = Duration(milliseconds: 250);
  static const int minQueryLength = 2;

  @override
  ConsumerState<PlayHubFriendsTab> createState() => _PlayHubFriendsTabState();
}

class _PlayHubFriendsTabState extends ConsumerState<PlayHubFriendsTab> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _seq = 0;
  String _query = '';
  bool _loading = false;
  bool _failed = false;
  List<FriendSearchUser> _people = const [];

  /// Users with a request / accept / decline / cancel / unblock in flight.
  final Set<String> _sending = <String>{};

  @override
  void initState() {
    super.initState();
    // Reload what was loaded earlier in the session (missed events are not
    // replayed); a first load is already in flight. After the first frame:
    // a reload sets provider state, which Riverpod forbids during build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (ref.read(friendsListProvider).hasValue) {
        unawaited(_refresh());
      } else if (ref.read(friendExtrasProvider).hasValue) {
        unawaited(ref.read(friendExtrasProvider.notifier).reload());
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _refresh() {
    unawaited(ref.read(friendExtrasProvider.notifier).reload());
    return ref.read(friendsListProvider.notifier).reload();
  }

  /// Runs [action] for [user] with the row showing "…" meanwhile.
  Future<void> _run(
    FriendSearchUser user,
    Future<void> Function(PlayHubFriendActions) action,
  ) async {
    if (_sending.contains(user.userId)) {
      return;
    }
    setState(() => _sending.add(user.userId));
    try {
      await action(PlayHubFriendActions(ref));
    } finally {
      if (mounted) {
        setState(() => _sending.remove(user.userId));
      }
    }
  }

  void _onChanged(String raw) {
    _debounce?.cancel();
    final trimmed = raw.trim();
    setState(() {
      _query = trimmed;
      _failed = false;
    });
    if (trimmed.length < PlayHubFriendsTab.minQueryLength) {
      _seq++;
      setState(() {
        _people = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(PlayHubFriendsTab.debounce, () => unawaited(_search()));
  }

  Future<void> _search() async {
    final query = _query;
    final seq = ++_seq;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final users = await ref
          .read(friendServiceProvider)
          .searchGameUsers(query);
      if (!mounted || seq != _seq) {
        return;
      }
      final overrides = ref.read(friendRelationshipOverridesProvider);
      final safety = ref.read(safetyProvider);
      setState(() {
        _people = rankUsersByQuery(
          applyDiscoverRelationshipOverrides(
            users.where((u) => !safety.hidesUser(u.userId)).toList(),
            overrides,
          ),
          query,
        ).take(userSearchResultLimit).toList(growable: false);
        _loading = false;
      });
    } catch (e, st) {
      _log.fine('search failed', e, st);
      if (!mounted || seq != _seq) {
        return;
      }
      if (isRateLimited(e)) {
        // Over the server's search limit (fast typing): no error. Keep what
        // is shown and try this query again once the server allows it.
        setState(() => _loading = _people.isEmpty);
        _debounce?.cancel();
        _debounce = Timer(rateLimitRetryDelay(e), () {
          if (mounted && _query == query) {
            unawaited(_search());
          }
        });
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _add(FriendSearchUser user) async {
    if (_sending.contains(user.userId)) {
      return;
    }
    setState(() => _sending.add(user.userId));
    try {
      await ref.read(friendServiceProvider).sendFriendRequest(user.userId);
      FriendRelationshipApplier.apply(
        ref,
        userId: user.userId,
        status: FriendRequestStatus.pendingSent,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _sending.remove(user.userId);
        _people = [
          for (final r in _people)
            if (r.userId == user.userId)
              r.withRelationship(FriendRequestStatus.pendingSent)
            else
              r,
        ];
      });
    } catch (e, st) {
      _log.warning('friend request failed', e, st);
      if (!mounted) {
        return;
      }
      setState(() => _sending.remove(user.userId));
      LocalNotification.showError(friendRequestFailureMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Relationship changes from WS/FCM (accepted, rejected) patch the rows.
    ref.listen(friendRelationshipOverridesProvider, (_, next) {
      if (_people.isEmpty) {
        return;
      }
      setState(() {
        _people = applyDiscoverRelationshipOverrides(_people, next);
      });
    });
    final friends = ref.watch(pvpFriendsProvider);
    final matches = ref.watch(pvpMatchesProvider);
    // Extra sections never hold up the friend list; they show once loaded.
    final extras =
        ref.watch(friendExtrasProvider).asData?.value ??
        const FriendExtrasResult();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PlayHubSearchField(
            controller: _controller,
            focusNode: _focus,
            hintText: 'Search friends or find people',
            onChanged: _onChanged,
          ),
        ),
        Expanded(
          child: friends.when(
            loading: () => const PlayHubLoading(),
            error: (_, _) => PlayHubMessage(
              text: "Couldn't load your friends.",
              actionLabel: 'Try again',
              onAction: _refresh,
            ),
            data: (all) => _list(all, matches, extras),
          ),
        ),
      ],
    );
  }

  Widget _list(
    List<FriendSearchUser> all,
    List<PvpMatch> matches,
    FriendExtrasResult extras,
  ) {
    final q = _query.toLowerCase();
    final searching = q.length >= PlayHubFriendsTab.minQueryLength;
    bool matchesQuery(FriendSearchUser u) =>
        q.isEmpty || u.displayName.toLowerCase().contains(q);
    final received = extras.received.where(matchesQuery).toList();
    final sent = extras.sent.where(matchesQuery).toList();
    final blocked = extras.blocked.where(matchesQuery).toList();
    final hasExtras =
        received.isNotEmpty || sent.isNotEmpty || blocked.isNotEmpty;
    if (all.isEmpty && matches.isEmpty && !hasExtras && !searching) {
      return PlayHubMessage(
        text: 'No friends yet. Search by name to add some.',
        actionLabel: 'Find friends',
        onAction: _focus.requestFocus,
      );
    }
    final live = q.isEmpty
        ? matches
        : matches.where((m) => m.name.toLowerCase().contains(q)).toList();
    final inMatch = {for (final m in matches) m.opponent.userId};
    final idle = [
      for (final f in all)
        if (!inMatch.contains(f.userId) &&
            (q.isEmpty || f.displayName.toLowerCase().contains(q)))
          f,
    ];
    final known = {
      for (final f in [...all, ...received, ...sent, ...blocked]) f.userId,
    };
    final people = [
      for (final p in _people)
        if (!known.contains(p.userId)) p,
    ];
    var index = 0;
    var sections = 0;
    List<Widget> section(
      String label,
      List<FriendSearchUser> users,
      Widget Function(FriendSearchUser) row,
    ) {
      if (users.isEmpty) {
        return const [];
      }
      return [
        if (sections++ > 0) const SizedBox(height: 12),
        PlayHubSectionLabel(label),
        for (var i = 0; i < users.length; i++)
          _animated(row(users[i]), index++, bottomGap: i < users.length - 1),
      ];
    }

    final rows = <Widget>[
      if (live.isNotEmpty) ...[
        if (sections++ > 0) const SizedBox(height: 12),
        const PlayHubSectionLabel('Live'),
        for (var i = 0; i < live.length; i++)
          _animated(
            _matchRow(live[i]),
            index++,
            bottomGap: i < live.length - 1,
          ),
      ],
      ...section('Requests', received, _receivedRow),
      ...section('Friends', idle, _friendRow),
      ...section('Sent', sent, _sentRow),
      ...section('Blocked', blocked, _blockedRow),
      if (searching) ..._peopleRows(people, index, sections == 0),
      if (!searching && sections == 0)
        const PlayHubMessage(text: 'No friend with that name.'),
    ];
    return RefreshIndicator(
      color: AppColors.primary,
      onRefresh: _refresh,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: 16),
        children: rows,
      ),
    );
  }

  /// The "People" section for a live search: a label, then the server's
  /// matches that are not friends yet, or the search's own state.
  List<Widget> _peopleRows(
    List<FriendSearchUser> people,
    int index,
    bool nothingAbove,
  ) {
    Widget state(String text, {String? actionLabel, VoidCallback? onAction}) {
      return PlayHubMessage(
        text: text,
        actionLabel: actionLabel,
        onAction: onAction,
        compact: true,
      );
    }

    return [
      if (!nothingAbove) const SizedBox(height: 12),
      const PlayHubSectionLabel('People'),
      if (_loading && people.isEmpty)
        const PlayHubLoading(compact: true)
      else if (_failed)
        state(
          "Couldn't search right now.",
          actionLabel: 'Try again',
          onAction: () => unawaited(_search()),
        )
      else if (people.isEmpty)
        state('No one found.')
      else
        for (var i = 0; i < people.length; i++)
          _animated(
            _personRow(people[i]),
            index + i,
            bottomGap: i < people.length - 1,
          ),
    ];
  }

  Widget _matchRow(PvpMatch match) {
    return PlayHubFriendRow(
      key: ValueKey(match.opponent.userId),
      friend: match.opponent,
      status: PlayHubMatchStatus.of(match.relation),
      onTap: () => widget.onOpenMatch(match),
    );
  }

  Widget _friendRow(FriendSearchUser friend) {
    return PlayHubFriendRow(
      key: ValueKey(friend.userId),
      friend: friend,
      status: PlayHubMatchStatus.idle,
      onTap: () => widget.onOpenFriend(friend),
      onChipTap: () => widget.onChallenge(friend),
    );
  }

  Widget _receivedRow(FriendSearchUser user) {
    final busy = _sending.contains(user.userId);
    return PlayHubFriendRow(
      key: ValueKey('received-${user.userId}'),
      friend: user,
      status: busy
          ? PlayHubMatchStatus.sending
          : PlayHubMatchStatus.acceptRequest,
      // Only the Accept button accepts: a tap on the row opens their card,
      // so nobody becomes a friend by touching the row.
      onTap: () => widget.onOpenFriend(user),
      onChipTap: busy
          ? null
          : () => unawaited(
              _run(user, (a) => a.answerRequest(user, accept: true)),
            ),
      secondaryLabel: busy ? null : 'Decline',
      onSecondary: () =>
          unawaited(_run(user, (a) => a.answerRequest(user, accept: false))),
    );
  }

  Widget _sentRow(FriendSearchUser user) {
    final busy = _sending.contains(user.userId);
    return PlayHubFriendRow(
      key: ValueKey('sent-${user.userId}'),
      friend: user,
      status: busy
          ? PlayHubMatchStatus.sending
          : PlayHubMatchStatus.cancelRequest,
      // Only the button cancels; the row opens their card.
      onTap: () => widget.onOpenFriend(user),
      onChipTap: busy
          ? null
          : () => unawaited(_run(user, (a) => a.cancelRequest(user))),
    );
  }

  Widget _blockedRow(FriendSearchUser user) {
    final busy = _sending.contains(user.userId);
    return PlayHubFriendRow(
      key: ValueKey('blocked-${user.userId}'),
      friend: user,
      status: busy ? PlayHubMatchStatus.sending : PlayHubMatchStatus.blocked,
      // Only the button unblocks.
      onTap: () {},
      onChipTap: busy
          ? null
          : () => unawaited(_run(user, (a) => a.unblock(user))),
    );
  }

  Widget _personRow(FriendSearchUser user) {
    final sending = _sending.contains(user.userId);
    final status = sending
        ? PlayHubMatchStatus.sending
        : PlayHubMatchStatus.ofFriendship(user.relationship);
    final canAdd = !sending && user.relationship == FriendRequestStatus.none;
    return PlayHubFriendRow(
      key: ValueKey('person-${user.userId}'),
      friend: user,
      status: status,
      // Only the button sends a request; the row opens their card.
      onTap: () => widget.onOpenFriend(user),
      onChipTap: canAdd ? () => unawaited(_add(user)) : null,
    );
  }

  Widget _animated(Widget row, int index, {required bool bottomGap}) {
    final animated = row
        .animate()
        .fadeIn(
          delay: RetroAnimationConfig.staggerDelay(index.clamp(0, 8)),
          duration: RetroAnimationConfig.quickDuration,
        )
        .slideY(begin: 0.12, end: 0, curve: Curves.easeOutCubic);
    if (!bottomGap) {
      return animated;
    }
    return Padding(padding: const EdgeInsets.only(bottom: 8), child: animated);
  }
}
