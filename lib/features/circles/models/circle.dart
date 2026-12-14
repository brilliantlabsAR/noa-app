import 'dart:convert';

/// The freed NPC that brings a circle invite (`npc` on the invite / push).
class CircleNpc {
  const CircleNpc({required this.name, this.npcId, this.imageUrl});

  final String name;
  final String? npcId;
  final String? imageUrl;

  static CircleNpc? fromJson(Object? raw) {
    final json = _map(raw);
    final name = json == null ? null : _str(json['name']);
    if (name == null) {
      return null;
    }
    return CircleNpc(
      name: name,
      npcId: _str(json!['npc_id']),
      imageUrl: _str(json['image_url']),
    );
  }
}

/// An open invite (`invite` on `GET circles/current/`): the thing and how
/// many, never who.
class CircleInvite {
  const CircleInvite({
    required this.circleId,
    required this.title,
    this.thing,
    this.invitedCount = 0,
    this.joinedCount = 0,
    this.npc,
    this.npcLine,
  });

  final String circleId;

  /// "Spanish circle".
  final String title;
  final String? thing;
  final int invitedCount;
  final int joinedCount;
  final CircleNpc? npc;

  /// What the NPC says ("You and 4 others have been talking about…").
  final String? npcLine;

  static CircleInvite? fromJson(Object? raw) {
    final json = _map(raw);
    final id = json == null ? null : _str(json['circle_id']);
    if (id == null) {
      return null;
    }
    final thing = _str(json!['thing']);
    return CircleInvite(
      circleId: id,
      title: _str(json['title']) ?? _titleFor(thing),
      thing: thing,
      invitedCount: _int(json['invited_count']),
      joinedCount: _int(json['joined_count']),
      npc: CircleNpc.fromJson(json['npc']),
      npcLine: _str(json['npc_line']),
    );
  }
}

/// One member, as only joined members see them.
class CircleMember {
  const CircleMember({
    required this.userId,
    required this.name,
    this.isMe = false,
    this.avatarId,
    this.avatarUrl,
  });

  final String userId;
  final String name;
  final bool isMe;
  final String? avatarId;

  /// Signed (~1 h); cache by [avatarId].
  final String? avatarUrl;

  static CircleMember? fromJson(Object? raw) {
    final json = _map(raw);
    final id = json == null ? null : _str(json['other_user_id']);
    if (id == null) {
      return null;
    }
    return CircleMember(
      userId: id,
      name: _str(json!['avatar_name']) ?? 'Player',
      isMe: json['is_me'] == true,
      avatarId: _str(json['avatar_id']),
      avatarUrl: _str(json['avatar_url']),
    );
  }
}

/// A member's reply to the week's question (no push; `unread` counts them).
class CircleReply {
  const CircleReply({
    required this.id,
    required this.name,
    required this.text,
    this.isMe = false,
  });

  final String id;
  final String name;
  final String text;
  final bool isMe;

  static CircleReply? fromJson(Object? raw) {
    final json = _map(raw);
    final text = json == null ? null : _str(json['text']);
    if (text == null) {
      return null;
    }
    return CircleReply(
      id: _str(json!['reply_id']) ?? '',
      name: _str(json['avatar_name']) ?? 'Player',
      text: text,
      isMe: json['is_me'] == true,
    );
  }
}

/// This week's question, every reply, and the player's own.
class CircleQuestion {
  const CircleQuestion({
    required this.questionId,
    required this.question,
    this.week,
    this.replies = const [],
    this.myReply,
    this.canReply = false,
  });

  final String questionId;
  final String question;
  final int? week;
  final List<CircleReply> replies;
  final String? myReply;
  final bool canReply;

  /// Everyone else's replies, oldest first.
  List<CircleReply> get othersReplies =>
      replies.where((r) => !r.isMe).toList(growable: false);

  static CircleQuestion? fromJson(Object? raw) {
    final json = _map(raw);
    final id = json == null ? null : _str(json['question_id']);
    final text = json == null ? null : _str(json['question']);
    if (id == null || text == null) {
      return null;
    }
    final rawReplies = json!['replies'];
    final mine = _map(json['my_reply']);
    return CircleQuestion(
      questionId: id,
      question: text,
      week: _intOrNull(json['week']),
      replies: [
        if (rawReplies is List)
          for (final r in rawReplies) ?CircleReply.fromJson(r),
      ],
      myReply: mine == null ? null : _str(mine['text']),
      canReply: json['can_reply'] == true,
    );
  }
}

/// A weekly story about the group (`latest_story`, or a `stories/` row).
class CircleStory {
  const CircleStory({required this.storyId, required this.text, this.week});

  final String storyId;
  final String text;
  final int? week;

  static CircleStory? fromJson(Object? raw) {
    final json = _map(raw);
    final id = json == null ? null : _str(json['story_id']);
    final text = json == null ? null : _str(json['text']);
    if (id == null || text == null) {
      return null;
    }
    return CircleStory(
      storyId: id,
      text: text,
      week: _intOrNull(json!['week']),
    );
  }
}

enum CircleStatus {
  /// Invites out; it starts once 3 have joined.
  forming,
  active,
  ended;

  static CircleStatus fromRaw(String? raw) => switch (raw) {
    'active' => active,
    'ended' || 'dropped' => ended,
    _ => forming,
  };
}

/// The player's circle (`circle` on `GET circles/current/`): an open one,
/// or one that ended in the last 7 days (members stay, for add friend).
class Circle {
  const Circle({
    required this.circleId,
    required this.title,
    required this.status,
    this.thing,
    this.myStatus,
    this.round = 1,
    this.endsAt,
    this.members = const [],
    this.question,
    this.latestStory,
    this.unreadReplies = 0,
    this.unreadStories = 0,
    this.canContinue = false,
    this.continuing = false,
  });

  final String circleId;
  final String title;
  final CircleStatus status;
  final String? thing;

  /// `joined` while in it, `done` after leaving or the end.
  final String? myStatus;
  final int round;
  final DateTime? endsAt;
  final List<CircleMember> members;
  final CircleQuestion? question;
  final CircleStory? latestStory;
  final int unreadReplies;
  final int unreadStories;

  /// The ending notice is out: the member can choose to keep going.
  final bool canContinue;

  /// They already chose to.
  final bool continuing;

  bool get isMember => myStatus == 'joined' && status != CircleStatus.ended;

  /// Everyone but the player.
  List<CircleMember> get others =>
      members.where((m) => !m.isMe).toList(growable: false);

  /// Something waiting on the player: a reply owed, something new to read,
  /// or the choice to keep going.
  bool get needsPlayer =>
      unreadReplies > 0 ||
      unreadStories > 0 ||
      (isMember && (question?.canReply ?? false)) ||
      (canContinue && !continuing);

  static Circle? fromJson(Object? raw) {
    final json = _map(raw);
    final id = json == null ? null : _str(json['circle_id']);
    if (id == null) {
      return null;
    }
    final thing = _str(json!['thing']);
    final rawMembers = json['members'];
    final unread = _map(json['unread']);
    return Circle(
      circleId: id,
      title: _str(json['title']) ?? _titleFor(thing),
      status: CircleStatus.fromRaw(_str(json['status'])),
      thing: thing,
      myStatus: _str(json['my_status']),
      round: _intOrNull(json['round']) ?? 1,
      endsAt: DateTime.tryParse(_str(json['ends_at']) ?? ''),
      members: [
        if (rawMembers is List)
          for (final m in rawMembers) ?CircleMember.fromJson(m),
      ],
      question: CircleQuestion.fromJson(json['question']),
      latestStory: CircleStory.fromJson(json['latest_story']),
      unreadReplies: unread == null ? 0 : _int(unread['replies']),
      unreadStories: unread == null ? 0 : _int(unread['stories']),
      canContinue: json['can_continue'] == true,
      continuing: json['continuing'] == true,
    );
  }
}

/// `GET circles/current/` (also the answer to join): at most one of the two.
class CircleCurrent {
  const CircleCurrent({this.circle, this.invite});

  final Circle? circle;
  final CircleInvite? invite;

  bool get needsPlayer => invite != null || (circle?.needsPlayer ?? false);

  static CircleCurrent fromJson(Map<String, dynamic> json) => CircleCurrent(
    circle: Circle.fromJson(json['circle']),
    invite: CircleInvite.fromJson(json['invite']),
  );
}

String _titleFor(String? thing) =>
    thing == null ? 'Your circle' : '$thing circle';

/// An object field, or the JSON string the phone push delivers it as.
Map<String, dynamic>? _map(Object? raw) {
  Object? value = raw;
  if (value is String && value.trim().startsWith('{')) {
    try {
      value = jsonDecode(value);
    } catch (_) {
      return null;
    }
  }
  return value is Map ? value.cast<String, dynamic>() : null;
}

int _int(Object? v) => _intOrNull(v) ?? 0;

int? _intOrNull(Object? v) {
  if (v is num) {
    return v.toInt();
  }
  return int.tryParse(v?.toString() ?? '');
}

String? _str(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}
