import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/constants/app_fonts.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/state/user_info_provider.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/posts_demo_mode_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_me_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/widgets/components/base_button.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// Dev Tools: Posts & Chat end to end against the real server (status,
/// post, chats, DM a friend, posts on the map), plus simulated live events
/// (a reply, a DM, the daily post, an expiry) that go through the real
/// message router: toasts, map, open thread / chat and the Halo pager,
/// without a second phone.
class PostsChatTestPanel extends ConsumerWidget {
  const PostsChatTestPanel({super.key});

  static const _longHaloText =
      'Mack: Anyone up for a walk at Lodhi Garden this evening? Meeting at '
      'the main gate around six, bring water and snacks. We can grab chai '
      'after if people are up for it. Reply here if you are coming!';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(postsMeProvider);
    final status = me.when(
      data: (m) =>
          'Has Halo: ${m.hasHalo ? 'yes' : 'no'} · rules: '
          '${m.termsAccepted ? 'accepted' : 'not yet (v${m.termsVersion})'} '
          '· can post: ${m.canPost ? 'yes' : 'no'} · max ${m.maxChars} / '
          'DM ${m.dmMaxChars}',
      error: (e, _) => "Couldn't load status: $e",
      loading: () => 'Loading status…',
    );
    final grid = ref.watch(postsGridProvider);
    final loaded = grid.livePosts(DateTime.now()).length;
    final unread = ref.watch(dmUnreadTotalProvider);
    final demo = ref.watch(postsDemoModeProvider);

    return LayoutBuilder(
      builder: (context, box) {
        Widget button(String text, VoidCallback onPressed) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: BaseButton(
            width: box.maxWidth,
            height: 40,
            text: text,
            onPressed: onPressed,
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            _heading('Demo data (no server, no Halo needed)'),
            const SizedBox(height: 4),
            _note(
              'Made-up posts around you, threads and chats. Replies and DMs '
              'you send get an answer a few seconds later (toast, Seen, '
              'Halo). Type "badword" or "ratelimit" to see those refusals.',
            ),
            if (!postsDemoAvailable)
              _note('Demo data is for debug and test-server builds only.')
            else
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Use demo data'),
                value: demo,
                onChanged: (on) {
                  ref.read(postsDemoModeProvider.notifier).set(on);
                  _refreshAll(ref);
                },
              ),
            if (demo) ...[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Demo: I have a Halo'),
                subtitle: const Text('Off shows the "needs Halo" card'),
                value: ref.read(postsDemoModeProvider.notifier).hasHalo,
                onChanged: (on) {
                  ref.read(postsDemoModeProvider.notifier).setHasHalo(on);
                  ref.invalidate(postsMeProvider);
                },
              ),
              button('SHOW THE POSTING RULES AGAIN', () {
                ref.read(postsDemoModeProvider.notifier).showRulesAgain();
                ref.invalidate(postsMeProvider);
                LocalNotification.showInfo('Rules show on your next post');
              }),
              button('RESET DEMO DATA', () {
                ref.read(postsDemoModeProvider.notifier).resetData();
                _refreshAll(ref);
                LocalNotification.showSuccess('Demo data reset');
              }),
            ],
            const SizedBox(height: 4),
            _heading(demo ? 'Status (demo)' : 'Status (real server)'),
            const SizedBox(height: 4),
            _note(status),
            _note(
              'Map: $loaded live post(s) loaded · unread DMs: $unread. '
              '"Has Halo" needs a Halo connection reported in the last '
              '3 days.',
            ),
            const SizedBox(height: 8),
            button('REFRESH STATUS', () {
              ref.invalidate(postsMeProvider);
              ref.invalidate(dmThreadsProvider);
            }),
            const SizedBox(height: 4),
            _heading(demo ? 'Open (demo)' : 'Open (real server)'),
            const SizedBox(height: 8),
            button('NEW POST', () => _onHome(ref, (c) => c.openCompose())),
            button('CHATS', () => _onHome(ref, (c) => c.openChats())),
            button(
              'POSTS ON THE MAP NOW',
              () => _onHome(ref, (c) => c.openLoadedPosts()),
            ),
            button('DM A FRIEND', () => _pickFriend(context, ref)),
            button('RELOAD MAP BUBBLES', () async {
              final grid = ref.read(postsGridProvider.notifier);
              await grid.reload(force: true);
              if (!context.mounted) {
                return;
              }
              final live = ref
                  .read(postsGridProvider)
                  .livePosts(DateTime.now())
                  .length;
              LocalNotification.showSuccess(
                'Map bubbles reloaded ($live live)',
              );
            }),
            const SizedBox(height: 4),
            _heading('Simulate live events (this phone only)'),
            const SizedBox(height: 4),
            _note(
              'Fake events through the real router: toast, map, open '
              'thread / chat and Halo. Nothing is sent to the server.',
            ),
            const SizedBox(height: 8),
            button('SIMULATE A REPLY TO MY POST', () => _simulateReply(ref)),
            button('SIMULATE A DM FROM A FRIEND', () => _simulateDm(ref)),
            button(
              'SIMULATE THE DAILY POST (HALO PAGER)',
              () => _simulateDaily(ref),
            ),
            button('SIMULATE A POST ENDING', () => _simulateExpiry(ref)),
          ],
        );
      },
    );
  }

  static Widget _heading(String text) => Text(
    text,
    style: const TextStyle(
      fontFamily: AppFonts.pixel,
      fontSize: 10,
      fontWeight: FontWeight.bold,
      color: AppColors.textColorBlack,
    ),
  );

  static Widget _note(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 11, color: AppColors.textColorGrey),
    ),
  );

  /// Status, chats and map bubbles again (after demo on / off / reset).
  static void _refreshAll(WidgetRef ref) {
    ref.read(postsTalkControllerProvider.notifier).closeAll();
    ref.invalidate(postsMeProvider);
    ref.invalidate(dmThreadsProvider);
    unawaited(ref.read(postsGridProvider.notifier).reload(force: true));
  }

  /// Talks open over the map: go Home first.
  Future<void> _onHome(
    WidgetRef ref,
    FutureOr<void> Function(PostsTalkController c) open,
  ) async {
    await ensureShellTab(ref.read, ShellTab.home);
    await open(ref.read(postsTalkControllerProvider.notifier));
  }

  Future<void> _pickFriend(BuildContext context, WidgetRef ref) async {
    List<FriendSearchUser> friends;
    try {
      friends = await ref.read(friendsListProvider.future);
    } catch (e) {
      LocalNotification.showError("Couldn't load friends: $e");
      return;
    }
    if (friends.isEmpty) {
      LocalNotification.showWarning('No friends yet: add one on the map');
      return;
    }
    if (!context.mounted) {
      return;
    }
    final picked = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('DM a friend'),
        children: [
          for (var i = 0; i < friends.length; i++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(i),
              child: Text(friends[i].displayName),
            ),
        ],
      ),
    );
    if (picked == null) {
      return;
    }
    final f = friends[picked];
    await _onHome(
      ref,
      (c) => c.openDmWith(
        userId: f.userId,
        name: f.displayName,
        avatarUrl: f.avatar,
      ),
    );
  }

  /// Fresh ids each tap: the deduper drops a repeat.
  static String _id(String kind) =>
      'devtools-$kind-${DateTime.now().microsecondsSinceEpoch}';

  static String _iso(DateTime t) => t.toUtc().toIso8601String();

  Map<String, dynamic> _author(String id, String name, {bool friend = true}) =>
      {
        'user_id': id,
        'name': name,
        'avatar_url': null,
        'has_halo': true,
        'is_friend': friend,
      };

  Future<void> _route(
    WidgetRef ref, {
    required String type,
    required Map<String, dynamic> data,
    String? title,
    String? body,
    bool silent = false,
  }) async {
    final flat = <String, dynamic>{
      'type': type,
      'category': PostsFcmTypes.category,
      ...data,
    };
    await ref
        .read(appMessageRouterProvider)
        .route(
          AppMessage(
            channel: AppMessageChannel.websocket,
            type: type,
            category: PostsFcmTypes.category,
            raw: flat,
            flat: flat,
            silent: silent,
            title: title,
            body: body,
          ),
        );
  }

  /// A reply to one of my posts on the map (a made-up one if none).
  Future<void> _simulateReply(WidgetRef ref) async {
    final now = DateTime.now();
    final mine = ref
        .read(postsGridProvider)
        .livePosts(now)
        .where((p) => p.isMine)
        .firstOrNull;
    final myId = ref.read(currentUserIdProvider) ?? 'me';
    final postId = mine?.id ?? _id('post');
    final post = <String, dynamic>{
      'post_id': postId,
      'author': _author(myId, 'You'),
      'text': mine?.text ?? 'A test post (simulated)',
      'location': null,
      'reply_count': (mine?.replyCount ?? 0) + 1,
      'last_reply_at': _iso(now),
      'expires_at': _iso(now.add(const Duration(hours: 24))),
      'created_at': _iso(mine?.createdAt ?? now),
      'can_reply': true,
      'is_mine': true,
    };
    const text = 'Count me in! See you at the gate 👋';
    await _route(
      ref,
      type: PostsFcmTypes.postReply,
      title: 'Test friend replied',
      body: text,
      data: {
        'post': post,
        'reply': {
          'reply_id': _id('reply'),
          'post_id': postId,
          'author': _author('devtools-friend', 'Test friend'),
          'text': text,
          'created_at': _iso(now),
          'is_mine': false,
        },
        'halo': true,
        'halo_text': 'Test friend: $text',
      },
    );
    if (mine == null) {
      LocalNotification.showInfo(
        'No post of yours on the map: the reply went to a made-up post',
      );
    }
  }

  /// A DM from my first friend (so it lands in that chat when it is open).
  Future<void> _simulateDm(WidgetRef ref) async {
    var friends = const <FriendSearchUser>[];
    try {
      friends = await ref.read(friendsListProvider.future);
    } catch (_) {
      // Made-up sender below.
    }
    final f = friends.isEmpty ? null : friends.first;
    final fromId = f?.userId ?? 'devtools-friend';
    final name = f?.displayName ?? 'Test friend';
    final now = DateTime.now();
    const text = 'Hey! Saw your post, want to meet up later?';
    await _route(
      ref,
      type: PostsFcmTypes.dm,
      title: name,
      body: text,
      data: {
        'dm': {
          'dm_id': _id('dm'),
          'thread_id': 'devtools-thread-$fromId',
          'from': {'user_id': fromId, 'name': name, 'avatar_url': f?.avatar},
          'text': text,
          'created_at': _iso(now),
          'read_at': null,
          'is_mine': false,
        },
        'halo': true,
        'halo_text': '$name: $text',
      },
    );
  }

  /// The once-a-day community post, with a long text to page on Halo.
  Future<void> _simulateDaily(WidgetRef ref) async {
    final now = DateTime.now();
    await _route(
      ref,
      type: PostsFcmTypes.postDaily,
      title: 'Mack posted nearby',
      body: _longHaloText.substring('Mack: '.length),
      data: {
        'post': {
          'post_id': _id('daily'),
          'author': _author('devtools-mack', 'Mack', friend: false),
          'text': _longHaloText.substring('Mack: '.length),
          'location': null,
          'reply_count': 0,
          'last_reply_at': null,
          'expires_at': _iso(now.add(const Duration(hours: 20))),
          'created_at': _iso(now),
          'can_reply': true,
          'is_mine': false,
        },
        'halo': true,
        'halo_text': _longHaloText,
      },
    );
  }

  /// Ends one post on the map (not mine first), like the server's tick.
  Future<void> _simulateExpiry(WidgetRef ref) async {
    final live = ref.read(postsGridProvider).livePosts(DateTime.now());
    if (live.isEmpty) {
      LocalNotification.showWarning('No posts on the map to end');
      return;
    }
    final target = live.where((p) => !p.isMine).firstOrNull ?? live.first;
    await _route(
      ref,
      type: PostsFcmTypes.postExpired,
      silent: true,
      data: {'post_id': target.id, 'reason': 'expired'},
    );
    LocalNotification.showSuccess(
      'Ended "${target.text.length > 30 ? '${target.text.substring(0, 30)}…' : target.text}" '
      'on this phone (reload brings it back)',
    );
  }
}
