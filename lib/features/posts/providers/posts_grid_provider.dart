import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/features/posts/constants/posts_constants.dart';
import 'package:noa/features/posts/models/post_models.dart';
import 'package:noa/features/posts/services/posts_repository.dart';

final _log = Logger('PostsGrid');

/// The post bubbles for the map area on screen.
class PostsGridState {
  const PostsGridState({this.cells = const [], this.bounds, this.grid});

  final List<PostCell> cells;
  final PostBounds? bounds;
  final double? grid;

  /// Every live post in view, newest first.
  List<Post> livePosts(DateTime now) {
    final out = <Post>[
      for (final cell in cells)
        for (final post in cell.posts)
          if (!post.isExpired(now)) post,
    ];
    out.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    return out;
  }
}

/// The server's grid step (degrees) for a map area: bigger cells when
/// zoomed out, so a crowded Global view stays one bubble per area.
double postsGridStepFor(PostBounds bounds) {
  final span = (bounds.north - bounds.south).abs();
  for (final s in PostsConstants.gridSteps) {
    if (span > s.overSpan) {
      return s.step;
    }
  }
  return PostsConstants.localGridStep;
}

/// Loads `GET /api/posts/grid/` for the map area and keeps it current with
/// live updates (a new friend post, a reply, an expiry) without refetching.
class PostsGridNotifier extends Notifier<PostsGridState> {
  int _gen = 0;
  DateTime? _loadedAt;

  /// The same area (inside what was loaded, same grid step) is not asked
  /// again sooner than this: the camera rests often (follow, bearing).
  static const Duration sameAreaFresh = PostsConstants.sameAreaFresh;

  @override
  PostsGridState build() {
    ref.onDispose(() => _gen++);
    return const PostsGridState();
  }

  /// Fetches the bubbles inside [bounds] (on Local, a padded area around it).
  /// A newer call wins; a failure keeps what is shown (posts are optional,
  /// never an error on the map).
  Future<void> load(PostBounds bounds, {bool force = false}) async {
    final grid = postsGridStepFor(bounds);
    final last = state.bounds;
    final at = _loadedAt;
    if (!force &&
        last != null &&
        at != null &&
        state.grid == grid &&
        _contains(last, bounds) &&
        DateTime.now().difference(at) < sameAreaFresh) {
      return;
    }
    final gen = ++_gen;
    final listMode = _listMode(bounds);
    final asked = listMode ? _padded(bounds) : bounds;
    try {
      final repo = ref.read(postsRepositoryProvider);
      // Local: the smallest server cell (~1 km) is the whole screen, so the
      // list is asked instead and every post gets its own bubble.
      final List<PostCell> cells;
      if (listMode) {
        final page = await repo.list(asked);
        cells = [
          for (final p in page.items)
            if (p.location != null)
              PostCell(
                cellId: 'post:${p.id}',
                lat: p.location!.lat,
                lng: p.location!.lng,
                count: 1,
                posts: [p],
              ),
        ];
      } else {
        cells = await repo.grid(bounds, grid: grid);
      }
      if (gen != _gen || !ref.mounted) {
        return;
      }
      _loadedAt = DateTime.now();
      state = PostsGridState(cells: cells, bounds: asked, grid: grid);
    } catch (e) {
      _log.fine('[POSTS] grid failed: $e');
    }
  }

  /// Reloads the last area (after posting, or on return to the map).
  Future<void> reload({bool force = false}) async {
    final bounds = state.bounds;
    if (bounds != null) {
      await load(bounds, force: force);
    }
  }

  /// A Local-sized area: the list, one bubble per post.
  static bool _listMode(PostBounds b) =>
      (b.north - b.south).abs() <= PostsConstants.listModeMaxSpan;

  /// [b] grown on every side by [PostsConstants.localAreaPadFraction] of its
  /// longer side, measured in metres so the pad is even at any latitude.
  /// An area across the date line is left as it is.
  static PostBounds _padded(PostBounds b) {
    if (b.west > b.east) {
      return b;
    }
    final midLat = (b.north + b.south) / 2;
    final cosLat = math.cos(midLat * math.pi / 180).abs().clamp(0.01, 1.0);
    final height = (b.north - b.south).abs();
    final widthAsLat = (b.east - b.west) * cosLat;
    final padLat =
        math.max(height, widthAsLat) * PostsConstants.localAreaPadFraction;
    final padLng = padLat / cosLat;
    return PostBounds(
      south: math.max(-90, b.south - padLat),
      west: math.max(-180, b.west - padLng),
      north: math.min(90, b.north + padLat),
      east: math.min(180, b.east + padLng),
    );
  }

  /// [inner] fully inside [outer]; either may cross the date line
  /// (`west > east`).
  static bool _contains(PostBounds outer, PostBounds inner) {
    if (inner.south < outer.south || inner.north > outer.north) {
      return false;
    }
    final outerWraps = outer.west > outer.east;
    final innerWraps = inner.west > inner.east;
    if (outerWraps == innerWraps) {
      return inner.west >= outer.west && inner.east <= outer.east;
    }
    if (outerWraps) {
      // A plain box sits on one side of the date line or the other.
      return inner.west >= outer.west || inner.east <= outer.east;
    }
    // Across the date line inside a plain box: only the whole world holds it.
    return outer.west <= -180 && outer.east >= 180;
  }

  /// A post that changed (a reply moved its expiry, a new count).
  void applyPost(Post post) {
    final found = state.cells.any((c) => c.posts.any((p) => p.id == post.id));
    if (!found) {
      return;
    }
    final cells = [
      for (final cell in state.cells)
        PostCell(
          cellId: cell.cellId,
          lat: cell.lat,
          lng: cell.lng,
          count: cell.count,
          posts: [for (final p in cell.posts) p.id == post.id ? post : p],
        ),
    ];
    state = PostsGridState(
      cells: cells,
      bounds: state.bounds,
      grid: state.grid,
    );
  }

  /// A new post (mine, or a `post_new` from a friend or from anyone on the
  /// map area I have open): shown at once when it falls inside that area.
  void addPost(Post post) {
    final loc = post.location;
    final bounds = state.bounds;
    if (loc == null || bounds == null || !_inside(bounds, loc)) {
      return;
    }
    if (state.cells.any((c) => c.posts.any((p) => p.id == post.id))) {
      applyPost(post);
      return;
    }
    final grid = state.grid ?? PostsConstants.localGridStep;
    final cells = [...state.cells];
    // Local: every post has its own bubble, a new one too.
    if (_listMode(bounds)) {
      cells.add(
        PostCell(
          cellId: 'post:${post.id}',
          lat: loc.lat,
          lng: loc.lng,
          count: 1,
          posts: [post],
        ),
      );
      state = PostsGridState(cells: cells, bounds: bounds, grid: state.grid);
      return;
    }
    final index = cells.indexWhere((c) => _sameCell(c, loc, grid));
    if (index >= 0) {
      final cell = cells[index];
      cells[index] = PostCell(
        cellId: cell.cellId,
        lat: cell.lat,
        lng: cell.lng,
        count: cell.count + 1,
        posts: [post, ...cell.posts].take(PostsConstants.cellMaxPosts).toList(),
      );
    } else {
      cells.add(
        PostCell(
          cellId: _cellIdFor(loc, grid),
          lat: loc.lat,
          lng: loc.lng,
          count: 1,
          posts: [post],
        ),
      );
    }
    state = PostsGridState(cells: cells, bounds: bounds, grid: state.grid);
  }

  /// The server's cell id for [loc]: `floor(lat/size):floor(lng/size):size`.
  static String _cellIdFor(PostLocation loc, double size) =>
      '${(loc.lat / size).floor()}:${(loc.lng / size).floor()}:$size';

  /// Whether [loc] falls in [cell]. A server cell's lat/lng is the mean of
  /// its posts, not its centre, so the match is by cell id; cells without
  /// one (demo data) fall back to half a step round their point.
  static bool _sameCell(PostCell cell, PostLocation loc, double grid) {
    final parts = cell.cellId.split(':');
    if (parts.length == 3) {
      final latIndex = int.tryParse(parts[0]);
      final lngIndex = int.tryParse(parts[1]);
      final size = double.tryParse(parts[2]);
      if (latIndex != null && lngIndex != null && size != null && size > 0) {
        return (loc.lat / size).floor() == latIndex &&
            (loc.lng / size).floor() == lngIndex;
      }
    }
    return (cell.lat - loc.lat).abs() <= grid / 2 &&
        (cell.lng - loc.lng).abs() <= grid / 2;
  }

  /// `post_expired` (or I deleted it).
  void removePost(String postId) {
    var removed = false;
    final cells = <PostCell>[];
    for (final cell in state.cells) {
      final posts = cell.posts.where((p) => p.id != postId).toList();
      if (posts.length != cell.posts.length) {
        removed = true;
      }
      if (posts.isEmpty && cell.posts.isNotEmpty) {
        continue;
      }
      cells.add(
        PostCell(
          cellId: cell.cellId,
          lat: cell.lat,
          lng: cell.lng,
          count: posts.length != cell.posts.length
              ? (cell.count - 1).clamp(posts.length, cell.count)
              : cell.count,
          posts: posts,
        ),
      );
    }
    if (removed) {
      state = PostsGridState(
        cells: cells,
        bounds: state.bounds,
        grid: state.grid,
      );
    }
  }

  static bool _inside(PostBounds b, PostLocation loc) {
    if (loc.lat < b.south || loc.lat > b.north) {
      return false;
    }
    if (b.west <= b.east) {
      return loc.lng >= b.west && loc.lng <= b.east;
    }
    // Bounds across the antimeridian.
    return loc.lng >= b.west || loc.lng <= b.east;
  }
}

final postsGridProvider = NotifierProvider<PostsGridNotifier, PostsGridState>(
  PostsGridNotifier.new,
);
