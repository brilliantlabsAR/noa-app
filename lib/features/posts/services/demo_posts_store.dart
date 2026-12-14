import 'dart:math' as math;

import 'package:noa/features/posts/models/dm_models.dart';
import 'package:noa/features/posts/models/post_models.dart';

/// A real person to borrow a name and face from (a friend), so the demo
/// looks like the app with people in it.
typedef DemoPerson = ({String userId, String name, String? avatarUrl});

/// Made-up Posts & Chat data for the developer demo, kept in memory for the
/// app run: posts around the first map area asked for (and a few far away
/// for Global), their replies, and chats with friends. Varied on purpose:
/// short and long texts, rings nearly full and nearly empty, empty threads
/// and long ones, unread chats, and a friend who has no Halo (they still
/// get your messages: only the sender needs one).
class DemoPostsStore {
  DemoPostsStore._();

  static final DemoPostsStore instance = DemoPostsStore._();

  /// "Has Halo" and the posting rules, flipped from the developer page to
  /// see the Halo card and the rules card.
  bool hasHalo = true;
  bool termsAccepted = false;

  final List<Post> posts = [];
  final Map<String, List<PostReply>> replies = {};
  final List<DmThread> threads = [];
  final Map<String, List<DirectMessage>> messages = {};

  bool _seeded = false;
  int _next = 0;

  String nextId(String kind) => 'demo-$kind-${_next++}';

  void reset() {
    posts.clear();
    replies.clear();
    threads.clear();
    messages.clear();
    _seeded = false;
    termsAccepted = false;
    hasHalo = true;
  }

  static const List<String> _names = [
    'Mack',
    'Ana',
    'Ravi',
    'Sofia',
    'Kenji',
    'Leila',
    'Tom',
    'Priya',
    'Diego',
    'Mei',
  ];

  static const List<String> _postTexts = [
    'Anyone up for a walk at Lodhi Garden this evening? 🌳',
    'Best momos near Hauz Khas? Asking for a hungry friend.',
    'Just saw the most amazing sunset from the rooftop 🌅',
    'Lost my keys near the metro, blue keychain. If anyone finds them, '
        'reply here!',
    'Coffee meetup tomorrow at 10, who is in? ☕',
    'Okay, long one. I have been wearing my Halo on every walk this week '
        'and asking Noa about the buildings I pass. Today it told me the '
        'story of the old stepwell behind the market, which I never knew '
        'existed even though I walk past it every single day. Highly '
        'recommend trying it on your next walk, and tell me what you find. '
        'I will post my favourite ones here.',
    'Testing my Halo camera on a walk, the captions are wild',
    'Rain again 🌧️',
  ];

  static const List<String> _replyTexts = [
    'Count me in!',
    'Where exactly? 👀',
    'Haha same',
    'I was there yesterday, so good',
    'Try the place next to the bookstore, trust me.',
    'Is this still on?',
    'Love this 🔥',
    'I can bring snacks',
    'Running late, save me a seat',
    'What time works for you?',
  ];

  static const List<String> _dmTexts = [
    'Hey! Saw your post',
    'Want to meet up later?',
    'Sure, where?',
    'The cafe near the park, 6?',
    'Perfect 👍',
    'Did you try the new Halo update?',
    'Yes! The captions are so much faster now',
    'Haha told you',
    'See you soon',
    'Running 5 min late, sorry!',
  ];

  /// Fills the store once, around [lat], [lng]. [people] lends real names
  /// and faces (friends); made-up ones fill the rest.
  void seedAround(
    double lat,
    double lng, {
    required List<DemoPerson> people,
    required DemoPerson me,
  }) {
    if (_seeded) {
      return;
    }
    _seeded = true;
    final rnd = math.Random(7);
    final now = DateTime.now();
    final cast = <DemoPerson>[
      ...people,
      for (var i = people.length; i < _names.length; i++)
        (userId: 'demo-user-$i', name: _names[i], avatarUrl: null),
    ];
    PostAuthor author(DemoPerson p, {bool friend = false}) => PostAuthor(
      userId: p.userId,
      name: p.name,
      avatarUrl: p.avatarUrl,
      hasHalo: true,
      isFriend: friend,
    );
    final meAuthor = PostAuthor(
      userId: me.userId,
      name: me.name,
      avatarUrl: me.avatarUrl,
      hasHalo: true,
    );

    // Nearby (Local): within ~350 m. Hours left vary so rings differ.
    const hoursLeft = [23.0, 18.0, 12.0, 6.0, 2.0, 0.6, 20.0, 3.0];
    const replyCounts = [12, 0, 3, 1, 25, 0, 5, 2];
    for (var i = 0; i < _postTexts.length; i++) {
      final mine = i == 6;
      final friend = !mine && i < 3;
      final dLat = (rnd.nextDouble() - 0.5) * 0.006;
      final dLng = (rnd.nextDouble() - 0.5) * 0.006;
      final expires = now.add(Duration(minutes: (hoursLeft[i] * 60).round()));
      final post = Post(
        id: nextId('post'),
        author: mine ? meAuthor : author(cast[i % cast.length], friend: friend),
        text: _postTexts[i],
        location: PostLocation(
          kind: friend || mine ? PostLocationKind.exact : PostLocationKind.city,
          lat: lat + dLat,
          lng: lng + dLng,
          cityName: 'Nearby',
        ),
        replyCount: replyCounts[i],
        createdAt: expires.subtract(const Duration(hours: 24)),
        lastReplyAt: replyCounts[i] > 0
            ? expires.subtract(const Duration(hours: 24))
            : null,
        expiresAt: expires,
        canReply: true,
        isMine: mine,
      );
      posts.add(post);
      replies[post.id] = _thread(post, replyCounts[i], cast, meAuthor, rnd);
    }

    // Far away (Global): other cities.
    const far = [
      (8.0, -3.0, 'Mumbai'),
      (-9.5, 12.0, 'Singapore'),
      (22.0, 30.0, 'Tokyo'),
      (-5.0, -60.0, 'Paris'),
      (12.0, -150.0, 'San Francisco'),
    ];
    for (var i = 0; i < far.length; i++) {
      final (dLat, dLng, city) = far[i];
      final p = cast[(i + 3) % cast.length];
      final post = Post(
        id: nextId('post'),
        author: author(p),
        text: _postTexts[(i + 2) % _postTexts.length],
        location: PostLocation(
          kind: PostLocationKind.city,
          lat: (lat + dLat).clamp(-80, 80),
          lng: ((lng + dLng + 180) % 360) - 180,
          cityName: city,
        ),
        replyCount: i,
        createdAt: now.subtract(Duration(hours: i + 1)),
        expiresAt: now.add(Duration(hours: 22 - i * 3)),
        canReply: true,
      );
      posts.add(post);
      replies[post.id] = _thread(post, i, cast, meAuthor, rnd);
    }

    // No place shared: in Latest posts only, never on the map.
    for (var i = 0; i < 2; i++) {
      final post = Post(
        id: nextId('post'),
        author: author(cast[(i + 5) % cast.length]),
        text: _postTexts[(i + 4) % _postTexts.length],
        replyCount: i,
        createdAt: now.subtract(Duration(minutes: 20 + i * 90)),
        expiresAt: now.add(Duration(hours: 20 - i * 4)),
        canReply: true,
      );
      posts.add(post);
      replies[post.id] = _thread(post, i, cast, meAuthor, rnd);
    }

    // Chats: friends first (so their card's Message opens the same chat).
    const unread = [2, 0, 1, 0];
    for (var i = 0; i < 4; i++) {
      final p = cast[i];
      final friend = author(p, friend: true);
      final threadId = nextId('thread');
      final list = _chat(threadId, friend, me, 12 + i * 8, rnd);
      messages[p.userId] = list;
      threads.add(
        DmThread(
          threadId: threadId,
          with_: friend,
          lastMessage: list.isEmpty ? null : list.last,
          unreadCount: unread[i],
          // Only the sender needs a Halo: every friend can get a DM.
          canDm: true,
        ),
      );
    }
  }

  /// A chat with [friend] the store has not seen (opened from a card).
  List<DirectMessage> chatWith(PostAuthor friend, DemoPerson me) {
    return messages.putIfAbsent(
      friend.userId,
      () => _chat(nextId('thread'), friend, me, 6, math.Random(3)),
    );
  }

  List<PostReply> _thread(
    Post post,
    int count,
    List<DemoPerson> cast,
    PostAuthor me,
    math.Random rnd,
  ) {
    final start = post.createdAt ?? DateTime.now();
    return [
      for (var i = 0; i < count; i++)
        PostReply(
          id: nextId('reply'),
          postId: post.id,
          author: i % 4 == 3
              ? me
              : PostAuthor(
                  userId: cast[(i + 1) % cast.length].userId,
                  name: cast[(i + 1) % cast.length].name,
                  avatarUrl: cast[(i + 1) % cast.length].avatarUrl,
                  hasHalo: true,
                ),
          text: _replyTexts[rnd.nextInt(_replyTexts.length)],
          createdAt: start.add(Duration(minutes: 5 + i * 9)),
          isMine: i % 4 == 3,
        ),
    ];
  }

  List<DirectMessage> _chat(
    String threadId,
    PostAuthor friend,
    DemoPerson me,
    int count,
    math.Random rnd,
  ) {
    final start = DateTime.now().subtract(Duration(minutes: count * 7));
    return [
      for (var i = 0; i < count; i++)
        DirectMessage(
          id: nextId('dm'),
          threadId: threadId,
          fromUserId: i.isEven ? friend.userId : me.userId,
          fromName: i.isEven ? friend.displayName : me.name,
          fromAvatarUrl: i.isEven ? friend.avatarUrl : me.avatarUrl,
          text: _dmTexts[(i + rnd.nextInt(3)) % _dmTexts.length],
          createdAt: start.add(Duration(minutes: i * 7)),
          readAt: start.add(Duration(minutes: i * 7 + 1)),
          isMine: i.isOdd,
        ),
    ];
  }

  /// A canned answer for a fake reply or DM.
  String cannedReply(math.Random rnd) =>
      _replyTexts[rnd.nextInt(_replyTexts.length)];

  String cannedDm(math.Random rnd) => _dmTexts[rnd.nextInt(_dmTexts.length)];
}
