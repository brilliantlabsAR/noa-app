import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/circles/models/circle.dart';
import 'package:noa/features/circles/services/circles_repository.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

final _log = Logger('Circles');

/// For the dot on 👾 and the Circle tab: read without marking it seen, so
/// `unread` still counts what is new. A failed read is no dot.
final circleBadgeProvider = FutureProvider.autoDispose<CircleCurrent?>((
  ref,
) async {
  try {
    return await ref.watch(circlesRepositoryProvider).current(markSeen: false);
  } catch (e) {
    _log.fine('circle badge read failed: $e');
    return null;
  }
});

/// The Circle tab: read on every open; viewing marks it seen (the counts
/// in this answer are still as they were).
final circleCurrentProvider = FutureProvider.autoDispose<CircleCurrent>(
  (ref) => ref.watch(circlesRepositoryProvider).current(),
);

/// A circle's moments, told in the shared NPC talk overlay like the other
/// game moments: the invite by the freed NPC that brings it, then the
/// week's question (one reply each), the Sunday story (read aloud), and
/// the choice to keep going. Never a Noa session.
class CircleNotifier extends Notifier<void> {
  bool _busy = false;
  String? _error;

  @override
  void build() {}

  // ── Opening ──────────────────────────────────────────────────────────────

  /// Push tap: read the circle now and open what the push was about.
  Future<void> openFromTap(String? type) async {
    final CircleCurrent current;
    try {
      current = await ref.read(circlesRepositoryProvider).current();
    } catch (e) {
      _log.info('circle read failed: $e');
      LocalNotification.showError("Couldn't open your circle.");
      return;
    }
    if (!ref.mounted) {
      return;
    }
    _refreshLists();
    final invite = current.invite;
    if (invite != null) {
      openInvite(invite);
      return;
    }
    final circle = current.circle;
    if (circle == null) {
      LocalNotification.showInfo('This circle is no longer open.');
      return;
    }
    if (type == CircleFcmTypes.story) {
      await openStories(circle);
    } else if (type == CircleFcmTypes.ending &&
        (circle.canContinue || circle.continuing)) {
      openEnding(circle);
    } else {
      openQuestion(circle);
    }
  }

  void openInvite(CircleInvite invite) {
    _reset();
    ref.read(npcTalkProvider.notifier).open(_inviteTalk(invite));
  }

  /// The week's question with everyone's replies, and the reply box while
  /// the player has not answered. A forming circle says so instead.
  void openQuestion(Circle circle) {
    _reset();
    ref.read(npcTalkProvider.notifier).open(_questionTalk(circle));
  }

  /// The newest story read aloud, earlier ones above it to scroll back to.
  Future<void> openStories(Circle circle) async {
    _reset();
    final latest = circle.latestStory;
    if (latest != null) {
      ref.read(npcTalkProvider.notifier).open(_storyTalk(circle, latest));
    }
    List<CircleStory> all;
    try {
      all = await ref.read(circlesRepositoryProvider).stories(circle.circleId);
    } catch (e) {
      _log.info('circle stories read failed: $e');
      if (latest == null) {
        LocalNotification.showError("Couldn't load the stories.");
      }
      return;
    }
    if (!ref.mounted || all.isEmpty) {
      if (latest == null && ref.mounted) {
        LocalNotification.showInfo('No story yet. The first comes on Sunday.');
      }
      return;
    }
    final newest = all.first;
    final talk = _storyTalk(circle, newest, earlier: all.skip(1).toList());
    if (latest == null) {
      ref.read(npcTalkProvider.notifier).open(talk);
    } else if (_isOnScreen(_storyId(circle))) {
      ref.read(npcTalkProvider.notifier).update(talk);
    }
  }

  void openEnding(Circle circle) {
    _reset();
    ref.read(npcTalkProvider.notifier).open(_endingTalk(circle));
  }

  void openLeave(Circle circle) {
    _reset();
    ref.read(npcTalkProvider.notifier).open(_leaveTalk(circle));
  }

  // ── Talks ────────────────────────────────────────────────────────────────

  NpcTalk _inviteTalk(CircleInvite invite, {bool joined = false}) {
    final npc = invite.npc;
    final others = invite.invitedCount - 1;
    final line =
        invite.npcLine ??
        'You and ${others > 0 ? '$others others' : 'a few others'} share '
            '${invite.thing ?? 'something'}. Want to join their circle?';
    return NpcTalk(
      id: _inviteId(invite.circleId),
      speaker: NpcTalkSpeaker(
        name: npc?.name ?? invite.title,
        imageUrl: npc?.imageUrl,
        cacheKey: npc?.npcId,
      ),
      header: invite.title,
      message: joined
          ? "You're in. The circle starts once 3 of you have joined."
          : line,
      footer: _error ?? _joinedLine(invite),
      actions: joined
          ? const []
          : [
              NpcTalkAction(
                label: _busy ? 'Joining…' : 'Join',
                primary: true,
                onTap: () => unawaited(_join(invite)),
              ),
              NpcTalkAction(
                label: 'Not now',
                onTap: () => unawaited(_decline(invite)),
              ),
            ],
      doneLabel: joined ? 'Got it' : null,
      // The X is "not now" without a decline: the invite stays open.
      speaks: !joined,
    );
  }

  static String _joinedLine(CircleInvite invite) {
    final joined = invite.joinedCount;
    final invited = invite.invitedCount;
    if (invited <= 0) {
      return 'Starts once 3 join';
    }
    return '$joined of $invited joined · starts once 3 join';
  }

  NpcTalk _questionTalk(Circle circle) {
    final q = circle.question;
    if (q == null) {
      return NpcTalk(
        id: _questionId(circle),
        speaker: NpcTalkSpeaker(name: circle.title),
        message: circle.status == CircleStatus.forming
            ? 'Your circle starts once 3 of you have joined. '
                  'The first question comes then.'
            : 'A new question comes every Monday.',
        footer: _membersLine(circle),
        doneLabel: 'Got it',
      );
    }
    final mine = q.myReply;
    return NpcTalk(
      id: _questionId(circle),
      speaker: NpcTalkSpeaker(name: circle.title),
      header: q.week == null ? null : 'Week ${q.week}',
      message: q.question,
      // Everyone else's replies under the question (never read aloud).
      points: [for (final r in q.othersReplies) '${r.name}: ${r.text}'],
      footer: _answeredLine(circle, q),
      reply: circle.isMember
          ? NpcTalkReply(
              hint: 'Your answer for the circle…',
              note: mine == null ? null : 'One answer each week.',
              canSend: q.canReply && mine == null,
              sending: _busy,
              sent: mine,
              error: _error,
              onSend: (text) => _reply(circle, q, text),
            )
          : null,
      doneLabel: 'Got it',
    );
  }

  static String _answeredLine(Circle circle, CircleQuestion q) {
    final total = circle.members.length;
    final answered = q.replies.length;
    if (total <= 0) {
      return answered == 1 ? '1 answer' : '$answered answers';
    }
    return '$answered of $total answered';
  }

  static String? _membersLine(Circle circle) {
    final n = circle.members.length;
    if (n <= 0) {
      return null;
    }
    return n == 1 ? '1 member' : '$n members';
  }

  NpcTalk _storyTalk(
    Circle circle,
    CircleStory story, {
    List<CircleStory> earlier = const [],
  }) {
    return NpcTalk(
      id: _storyId(circle),
      speaker: NpcTalkSpeaker(name: circle.title),
      header: story.week == null ? null : 'Week ${story.week}',
      message: story.text,
      // Older stories above, oldest first: scroll up to reread.
      earlier: [
        for (final past in earlier.reversed)
          NpcTalkEarlier(
            title: circle.title,
            text: past.text,
            header: past.week == null ? null : 'Week ${past.week}',
          ),
      ],
      lineFade: true,
      doneLabel: 'Got it',
    );
  }

  NpcTalk _endingTalk(Circle circle, {bool chose = false}) {
    final keeping = chose || circle.continuing;
    return NpcTalk(
      id: 'circle_ending:${circle.circleId}',
      speaker: NpcTalkSpeaker(name: circle.title),
      message: keeping
          ? 'You chose to keep going. If 3 or more of you do, the circle '
                'runs 4 more weeks.'
          : 'Your ${circle.title} ends in a couple of days. '
                'Want to keep going?',
      footer: _error,
      actions: keeping
          ? const []
          : [
              NpcTalkAction(
                label: _busy ? 'Saving…' : 'Keep going',
                primary: true,
                onTap: () => unawaited(_keepGoing(circle)),
              ),
              NpcTalkAction(
                label: 'Let it end',
                onTap: () => ref.read(npcTalkProvider.notifier).dismiss(),
              ),
            ],
      doneLabel: keeping ? 'Got it' : null,
    );
  }

  NpcTalk _leaveTalk(Circle circle) {
    return NpcTalk(
      id: 'circle_leave:${circle.circleId}',
      speaker: NpcTalkSpeaker(name: circle.title),
      message:
          "Leave the ${circle.title}? You won't see its questions or "
          'stories any more.',
      footer: _error,
      actions: [
        NpcTalkAction(
          label: 'Stay',
          primary: true,
          onTap: () => ref.read(npcTalkProvider.notifier).dismiss(),
        ),
        NpcTalkAction(
          label: _busy ? 'Leaving…' : 'Leave',
          onTap: () => unawaited(_leave(circle)),
        ),
      ],
      speaks: false,
    );
  }

  // ── Moves ────────────────────────────────────────────────────────────────

  Future<void> _join(CircleInvite invite) async {
    if (_busy) {
      return;
    }
    _busy = true;
    _error = null;
    _update(_inviteId(invite.circleId), () => _inviteTalk(invite));
    try {
      final now = await ref
          .read(circlesRepositoryProvider)
          .join(invite.circleId);
      _busy = false;
      _refreshLists();
      final circle = now.circle;
      if (!ref.mounted || !_isOnScreen(_inviteId(invite.circleId))) {
        return;
      }
      if (circle != null && circle.question != null) {
        ref.read(npcTalkProvider.notifier).open(_questionTalk(circle));
      } else {
        _update(
          _inviteId(invite.circleId),
          () => _inviteTalk(invite, joined: true),
        );
      }
    } catch (e) {
      _busy = false;
      _error = _message(e, "Couldn't join. Try again.");
      if (_isStale(e)) {
        _refreshLists();
      }
      _update(_inviteId(invite.circleId), () => _inviteTalk(invite));
    }
  }

  Future<void> _decline(CircleInvite invite) async {
    ref.read(npcTalkProvider.notifier).dismiss();
    try {
      await ref.read(circlesRepositoryProvider).decline(invite.circleId);
      _refreshLists();
    } catch (e) {
      _log.info('circle decline failed: $e');
    }
  }

  /// The one reply; true when sent (the box then clears). A refusal keeps
  /// the text with the server's reason.
  Future<bool> _reply(Circle circle, CircleQuestion q, String text) async {
    if (_busy) {
      return false;
    }
    _busy = true;
    _error = null;
    _update(_questionId(circle), () => _questionTalk(circle));
    try {
      await ref
          .read(circlesRepositoryProvider)
          .reply(
            circleId: circle.circleId,
            questionId: q.questionId,
            text: text,
          );
    } catch (e) {
      _busy = false;
      _error = _message(e, "Couldn't send. Try again.");
      _update(_questionId(circle), () => _questionTalk(circle));
      if (_isStale(e)) {
        _refreshLists();
        unawaited(_reread(circle));
      }
      return false;
    }
    _busy = false;
    _refreshLists();
    // Re-read: the reply now shows with everyone else's.
    await _reread(circle);
    return true;
  }

  /// Redraws the open question from a fresh read (a new week, the circle
  /// ended, or the reply landed).
  Future<void> _reread(Circle circle) async {
    try {
      final now = await ref.read(circlesRepositoryProvider).current();
      final fresh = now.circle;
      if (fresh != null && ref.mounted) {
        _update(_questionId(circle), () => _questionTalk(fresh));
      }
    } catch (e) {
      _log.fine('circle re-read failed: $e');
    }
  }

  Future<void> _keepGoing(Circle circle) async {
    if (_busy) {
      return;
    }
    final id = 'circle_ending:${circle.circleId}';
    _busy = true;
    _error = null;
    _update(id, () => _endingTalk(circle));
    try {
      await ref.read(circlesRepositoryProvider).keepGoing(circle.circleId);
      _busy = false;
      _refreshLists();
      _update(id, () => _endingTalk(circle, chose: true));
    } catch (e) {
      _busy = false;
      _error = _message(e, "Couldn't save. Try again.");
      if (_isStale(e)) {
        _refreshLists();
      }
      _update(id, () => _endingTalk(circle));
    }
  }

  Future<void> _leave(Circle circle) async {
    if (_busy) {
      return;
    }
    final id = 'circle_leave:${circle.circleId}';
    _busy = true;
    _error = null;
    _update(id, () => _leaveTalk(circle));
    try {
      await ref.read(circlesRepositoryProvider).leave(circle.circleId);
      _busy = false;
      _refreshLists();
      if (ref.mounted && _isOnScreen(id)) {
        ref.read(npcTalkProvider.notifier).dismiss();
      }
      LocalNotification.showInfo('You left the ${circle.title}.');
    } catch (e) {
      _busy = false;
      _error = _message(e, "Couldn't leave. Try again.");
      if (_isStale(e)) {
        _refreshLists();
      }
      _update(id, () => _leaveTalk(circle));
    }
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  void _reset() {
    _busy = false;
    _error = null;
  }

  /// Redraws [build] only while talk [id] is still the one on screen.
  void _update(String id, NpcTalk Function() build) {
    if (ref.mounted && _isOnScreen(id)) {
      ref.read(npcTalkProvider.notifier).update(build());
    }
  }

  bool _isOnScreen(String id) => ref.read(npcTalkProvider).talk?.id == id;

  void _refreshLists() {
    if (!ref.mounted) {
      return;
    }
    ref.invalidate(circleBadgeProvider);
    ref.invalidate(circleCurrentProvider);
  }

  /// Refusals after which the circle moved on (closed, already answered,
  /// a new week): the lists and the talk re-read what is true now.
  static const _staleCodes = {
    'circle_expired',
    'circle_closed',
    'circle_not_active',
    'circle_not_member',
    'circle_not_invited',
    'circle_already_replied',
    'circle_question_closed',
    'circle_not_found',
  };

  static bool _isStale(Object e) =>
      e is ApiException && _staleCodes.contains(e.errorCode);

  static String _message(Object e, String fallback) {
    if (e is ApiException && e.message.trim().isNotEmpty) {
      return e.message.trim();
    }
    _log.info('circle move failed: $e');
    return fallback;
  }

  static String _inviteId(String circleId) => 'circle_invite:$circleId';
  static String _questionId(Circle c) => 'circle_question:${c.circleId}';
  static String _storyId(Circle c) => 'circle_story:${c.circleId}';
}

final circleProvider = NotifierProvider<CircleNotifier, void>(
  CircleNotifier.new,
);
