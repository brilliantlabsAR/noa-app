import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

/// One speech bubble for the map (world draws it): the newest live post of
/// a grid cell, with how many more posts the cell holds. Plain fields, so
/// the map does not depend on the posts models.
class PostMapBubble {
  const PostMapBubble({
    required this.postId,
    required this.cellId,
    required this.lat,
    required this.lng,
    required this.text,
    required this.authorUserId,
    required this.authorName,
    required this.life,
    this.avatarUrl,
    this.avatarCacheKey,
    this.embryoAsset,
    this.isFriend = false,
    this.isMine = false,
    this.replyCount = 0,
    this.morePosts = 0,
    this.createdAt,
  });

  final String postId;
  final String cellId;
  final double lat;
  final double lng;
  final String text;
  final String authorUserId;
  final String authorName;
  final String? avatarUrl;
  final String? avatarCacheKey;

  /// The author's embryo at their step when they have no avatar yet, as on
  /// the map pins (null with an avatar, or until it is looked up).
  final String? embryoAsset;
  final bool isFriend;
  final bool isMine;
  final int replyCount;

  /// Other live posts in the same cell ("+4").
  final int morePosts;

  /// 1.0 just posted / replied to, 0.0 about to end (the bubble's ring).
  final double life;
  final DateTime? createdAt;

  /// Mine first, then friends, then newest: who wins when bubbles collide.
  int get priority {
    final base = isMine ? 0 : (isFriend ? 1 : 2);
    const cap = PostsConstants.bubbleAgeCapMinutes;
    final age = createdAt == null
        ? cap
        : DateTime.now().difference(createdAt!).inMinutes.clamp(0, cap);
    return base * (cap + 1) + age;
  }

  /// This bubble over [atLat], [atLng]: where its author's face is drawn.
  PostMapBubble at(double atLat, double atLng) => PostMapBubble(
    postId: postId,
    cellId: cellId,
    lat: atLat,
    lng: atLng,
    text: text,
    authorUserId: authorUserId,
    authorName: authorName,
    life: life,
    avatarUrl: avatarUrl,
    avatarCacheKey: avatarCacheKey,
    embryoAsset: embryoAsset,
    isFriend: isFriend,
    isMine: isMine,
    replyCount: replyCount,
    morePosts: morePosts,
    createdAt: createdAt,
  );

  /// Changes whenever the drawn picture would (text, counts, ring step).
  String get drawKey =>
      '$postId|$replyCount|$morePosts|'
      '${(life * PostsConstants.bubbleRingSteps).ceil()}|'
      '${avatarCacheKey ?? embryoAsset ?? ''}';
}

/// Ticks once a minute while bubbles are shown, so rings shrink and ended
/// posts drop off without a refetch.
final _postBubbleClockProvider = StreamProvider<DateTime>((ref) {
  return Stream<DateTime>.periodic(
    PostsConstants.bubbleClock,
    (_) => DateTime.now(),
  );
});

final postMapBubblesProvider = Provider<List<PostMapBubble>>((ref) {
  final grid = ref.watch(postsGridProvider);
  final now = ref.watch(_postBubbleClockProvider).value ?? DateTime.now();
  // Someone's embryo (no avatar yet) was looked up: redraw their bubble.
  ref.watch(postsPortraitsProvider);
  final portraits = ref.read(postsPortraitsProvider.notifier);
  final out = <PostMapBubble>[];
  for (final cell in grid.cells) {
    final live = [
      for (final p in cell.posts)
        if (!p.isExpired(now)) p,
    ];
    if (live.isEmpty) {
      continue;
    }
    // Always the newest, so an area's bubble changes as people post (yours
    // and friends' stay one tap away in its "+N" list).
    live.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    final top = live.first;
    final loc = top.location;
    final total = cell.count > live.length ? cell.count : live.length;
    out.add(
      PostMapBubble(
        postId: top.id,
        cellId: cell.cellId,
        // A friend's exact spot when known, else the cell centre.
        lat: loc?.lat ?? cell.lat,
        lng: loc?.lng ?? cell.lng,
        text: top.text,
        authorUserId: top.author.userId,
        authorName: top.author.displayName,
        avatarUrl: top.author.avatarUrl,
        avatarCacheKey: top.author.avatarCacheKey,
        embryoAsset: portraits.embryoFor(top.author),
        isFriend: top.author.isFriend,
        isMine: top.isMine,
        replyCount: top.replyCount,
        morePosts: total - 1,
        life: top.lifeLeft(now),
        createdAt: top.createdAt,
      ),
    );
  }
  return out;
});

/// The player's newest live post among those loaded on the map, or null.
/// Shown in the callout over their avatar, not as a map bubble.
final myLivePostProvider = Provider<Post?>((ref) {
  final grid = ref.watch(postsGridProvider);
  final now = ref.watch(_postBubbleClockProvider).value ?? DateTime.now();
  for (final post in grid.livePosts(now)) {
    if (post.isMine) {
      return post;
    }
  }
  return null;
});

/// What the map calls: load bubbles for the area on screen, and open a
/// tapped bubble.
class PostMapActions {
  PostMapActions(this._ref);

  final Ref _ref;

  Future<void> loadArea({
    required double south,
    required double west,
    required double north,
    required double east,
  }) {
    return _ref
        .read(postsGridProvider.notifier)
        .load(
          PostBounds.fromMapView(
            south: south,
            west: west,
            north: north,
            east: east,
          ),
        );
  }

  /// A bubble tap: its post, or (more than one in the cell) the list.
  void openBubble(String postId) {
    final grid = _ref.read(postsGridProvider);
    for (final cell in grid.cells) {
      for (final post in cell.posts) {
        if (post.id != postId) {
          continue;
        }
        final controller = _ref.read(postsTalkControllerProvider.notifier);
        if (cell.posts.length > 1 || cell.count > 1) {
          controller.openCellPosts(cell);
        } else {
          controller.openPost(post);
        }
        return;
      }
    }
    _ref.read(postsTalkControllerProvider.notifier).openPostById(postId);
  }

  /// The callout over the player's avatar: their own post and its replies,
  /// never the cell's list.
  void openMine(String postId) {
    final controller = _ref.read(postsTalkControllerProvider.notifier);
    for (final cell in _ref.read(postsGridProvider).cells) {
      for (final post in cell.posts) {
        if (post.id == postId) {
          controller.openPost(post);
          return;
        }
      }
    }
    controller.openPostById(postId);
  }
}

final postMapActionsProvider = Provider<PostMapActions>(PostMapActions.new);

/// Everyone with a live post loaded on the map: their faces lead the
/// Global map's piles, even ahead of friends (they have something to read).
final postAuthorIdsOnMapProvider = Provider<Set<String>>((ref) {
  final grid = ref.watch(postsGridProvider);
  final now = ref.watch(_postBubbleClockProvider).value ?? DateTime.now();
  return {
    for (final cell in grid.cells)
      for (final p in cell.posts)
        if (!p.isExpired(now) && p.author.userId.isNotEmpty) p.author.userId,
  };
});
