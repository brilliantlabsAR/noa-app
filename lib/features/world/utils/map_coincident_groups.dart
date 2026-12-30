import 'dart:math' as math;

import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_cluster_pile_layout.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/models/friend_search_user.dart';

/// Merges Global markers — solos *and* backend piles — that would overlap on
/// screen into one pile, so nothing is ever drawn on top of something else.
/// Two backend piles that would touch first draw fewer faces each (a bigger
/// "+N"), and merge only if they still touch at one face each — so two
/// regions stay two piles where there is room.
///
/// - Anchors on the first backend pile in a group (keeps its `cellId`, so a
///   search inject stays attached), else on the first solo. Never invents a
///   new lat/lng.
/// - Merged reps are those with a live post first (the server's
///   `hasLivePost`, or [posterIds] from the posts loaded), then
///   friends, then leaderboard rank, capped at
///   [MapClusterConstants.maxVisibleAvatars]; `count` is the sum. A server
///   pile left alone keeps its own order behind its posters.
/// - [selfUserId] is a pin like any other: alone it stays a solo at its own
///   GPS; touching a pile it joins as the first face (what everyone else
///   already sees at that spot), so it never sits on top of the pile.
///   "Me" is stripped from backend representatives first (and taken off the
///   count) so the viewer's own pin is counted exactly once.
abstract final class MapCoincidentGroups {
  MapCoincidentGroups._();

  /// Exact-GPS coincident (~110 m) — the floor when no zoom is known.
  static const double epsilonDegrees =
      MapClusterConstants.globalScreenOverlapDegrees;

  /// With [zoom], markers merge when their drawn boxes (pile width and
  /// height, plus the "+N" circle) would come closer than
  /// [MapClusterConstants.pileGapPx] on screen; merging repeats until no
  /// two boxes touch, since a bigger pile can reach the next one. Without
  /// [zoom], pins within [cellDegrees] of each other merge.
  ///
  /// [extraFaceCellId]: the pile a searched player is shown in on top of
  /// its own faces, so it is measured one face wider.
  static ({List<FriendLocation> solos, List<MapPresenceCluster> clusters})
  apply({
    required List<FriendLocation> solos,
    required List<MapPresenceCluster> existingClusters,
    required String selfUserId,
    double cellDegrees = epsilonDegrees,
    double? zoom,
    String? extraFaceCellId,
    Set<String> posterIds = const {},
  }) {
    final selfId = selfUserId.trim();
    final clusters = _withoutSelfRepresentative(existingClusters, selfId);
    final radius = cellDegrees > 0 ? cellDegrees : epsilonDegrees;

    final claimed = <String>{
      for (final c in clusters)
        for (final u in c.representatives)
          if (u.userId.isNotEmpty) u.userId,
    };

    final outSolos = <FriendLocation>[];
    final nodes = <_Node>[];
    for (final c in clusters) {
      nodes.add(_Node.cluster(c));
    }
    for (final f in solos) {
      if (f.userId.isEmpty || claimed.contains(f.userId)) {
        continue;
      }
      nodes.add(_Node.solo(f));
    }

    final groups = zoom == null
        ? [
            for (final g in _groupByRadius(nodes, radius))
              (nodes: g, faceCap: MapClusterConstants.maxVisibleAvatars),
          ]
        : _groupByDrawnBox(nodes, zoom, extraFaceCellId: extraFaceCellId);

    final outClusters = <MapPresenceCluster>[];
    for (final (nodes: group, :faceCap) in groups) {
      if (group.length == 1) {
        final only = group.first;
        if (only.cluster != null) {
          outClusters.add(
            _capFaces(_postersFirst(only.cluster!, posterIds, selfId), faceCap),
          );
        } else {
          outSolos.add(only.solo!);
        }
        continue;
      }
      // Anchor: first backend pile keeps its identity; else the first solo.
      final anchor = group.firstWhere(
        (n) => n.cluster != null,
        orElse: () => group.first,
      );
      final reps = <FriendSearchUser>[];
      final seen = <String>{};
      var count = 0;
      for (final n in group) {
        count += n.count;
        for (final u in n.reps) {
          if (u.userId.isNotEmpty && seen.add(u.userId)) {
            reps.add(u);
          }
        }
      }
      reps.sort((a, b) => _postersThenFriendsThenRank(a, b, posterIds));
      // Self leads the pile so no face cap can drop it.
      if (selfId.isNotEmpty) {
        final selfAt = reps.indexWhere((u) => u.userId == selfId);
        if (selfAt > 0) {
          reps.insert(0, reps.removeAt(selfAt));
        }
      }
      outClusters.add(
        MapPresenceCluster(
          cellId:
              anchor.cluster?.cellId ??
              '${MapPresenceCluster.syntheticCellPrefix}'
                  '${_cellKey(anchor.lat, anchor.lng, radius)}',
          count: count,
          latitude: anchor.lat,
          longitude: anchor.lng,
          representatives: reps
              .take(math.min(faceCap, MapClusterConstants.maxVisibleAvatars))
              .toList(growable: false),
          memberCellIds: [
            for (final n in group)
              if (n.cluster != null) ...n.cluster!.serverCellIds,
          ],
          knownMembers: List.unmodifiable(reps),
        ),
      );
    }

    return (solos: outSolos, clusters: outClusters);
  }

  /// Greedy: each node joins the first group whose first node is within
  /// [radius] degrees.
  static List<List<_Node>> _groupByRadius(List<_Node> nodes, double radius) {
    final groups = <List<_Node>>[];
    for (final node in nodes) {
      List<_Node>? home;
      for (final g in groups) {
        if (_within(g.first, node, radius)) {
          home = g;
          break;
        }
      }
      if (home != null) {
        home.add(node);
      } else {
        groups.add([node]);
      }
    }
    return groups;
  }

  /// Merges groups whose drawn boxes touch at [zoom] until none do. A group
  /// is drawn at its first node. Order is fixed (backend piles before solos,
  /// bigger piles first, then by id) so the same people always give the same
  /// piles at the same spots, whatever order the server listed them in.
  ///
  /// Two backend piles that touch shed faces first ([_shrinkApart]); only
  /// if they still touch at one face each do they merge.
  static List<({List<_Node> nodes, int faceCap})> _groupByDrawnBox(
    List<_Node> nodes,
    double zoom, {
    String? extraFaceCellId,
  }) {
    final ordered = [...nodes]..sort(_anchorOrder);
    final worldPx = 512.0 * math.pow(2.0, zoom.clamp(0.0, 22.0));
    final groups = [
      for (final n in ordered)
        _Box(
          n,
          _xPx(n.lng, worldPx),
          _yPx(n.lat, worldPx),
          worldPx,
          extraFaces:
              extraFaceCellId != null && n.cluster?.cellId == extraFaceCellId
              ? 1
              : 0,
        ),
    ];
    // A pile that grew can reach one it cleared before: pass until quiet.
    var merged = true;
    while (merged) {
      merged = false;
      for (var i = 0; i < groups.length; i++) {
        var j = i + 1;
        while (j < groups.length) {
          if (groups[i].touches(groups[j])) {
            final a = groups[i];
            final b = groups[j];
            if (a.isServerPile && b.isServerPile && _shrinkApart(a, b)) {
              j++;
              continue;
            }
            a.absorb(groups.removeAt(j));
            merged = true;
            j = i + 1;
          } else {
            j++;
          }
        }
      }
    }
    return [for (final g in groups) (nodes: g.nodes, faceCap: g.faceCap)];
  }

  /// Takes one face off each of [a] and [b] at a time until they no longer
  /// touch. False (and both left at one face) when even that is not enough.
  static bool _shrinkApart(_Box a, _Box b) {
    while (a.touches(b)) {
      final shrankA = a.dropFace();
      final shrankB = b.dropFace();
      if (!shrankA && !shrankB) {
        return false;
      }
    }
    return true;
  }

  /// [c] drawn with at most [faceCap] faces; the rest move into its "+N"
  /// list, which keeps everyone the server sent.
  static MapPresenceCluster _capFaces(MapPresenceCluster c, int faceCap) {
    if (c.representatives.length <= faceCap) {
      return c;
    }
    return MapPresenceCluster(
      cellId: c.cellId,
      count: c.count,
      latitude: c.latitude,
      longitude: c.longitude,
      representatives: c.representatives.take(faceCap).toList(growable: false),
      memberCellIds: c.memberCellIds,
      knownMembers: c.knownMembers.isNotEmpty
          ? c.knownMembers
          : c.representatives,
    );
  }

  static int _anchorOrder(_Node a, _Node b) {
    final ac = a.cluster != null;
    final bc = b.cluster != null;
    if (ac != bc) {
      return ac ? -1 : 1;
    }
    if (a.count != b.count) {
      return b.count.compareTo(a.count);
    }
    return a.id.compareTo(b.id);
  }

  /// Web-Mercator pixel x / y at a world width of [worldPx] (512 px tiles,
  /// as [WorldMarkerMetrics.soloFoldDegreesForZoom]).
  static double _xPx(double lng, double worldPx) => (lng + 180) / 360 * worldPx;

  static double _yPx(double lat, double worldPx) {
    final rad = lat.clamp(-85.05, 85.05) * math.pi / 180;
    final merc = math.log(math.tan(math.pi / 4 + rad / 2));
    return (1 - merc / math.pi) / 2 * worldPx;
  }

  /// Chebyshev distance in degrees — matches how far apart two pins must be
  /// before their sprites stop overlapping at the current zoom.
  static bool _within(_Node a, _Node b, double radius) {
    return (a.lat - b.lat).abs() <= radius && (a.lng - b.lng).abs() <= radius;
  }

  /// Someone with a live post leads, even over friends (they have something
  /// to read); then [_friendsFirstThenRank].
  static int _postersThenFriendsThenRank(
    FriendSearchUser a,
    FriendSearchUser b,
    Set<String> posterIds,
  ) {
    final ap = a.hasLivePost || posterIds.contains(a.userId);
    final bp = b.hasLivePost || posterIds.contains(b.userId);
    if (ap != bp) {
      return ap ? -1 : 1;
    }
    return _friendsFirstThenRank(a, b);
  }

  /// A server pile with posters among its faces: they move to the front
  /// (after you), the rest keep the server's order.
  static MapPresenceCluster _postersFirst(
    MapPresenceCluster c,
    Set<String> posterIds,
    String selfId,
  ) {
    bool posted(FriendSearchUser u) =>
        u.hasLivePost || posterIds.contains(u.userId);
    if (!c.representatives.any(posted)) {
      return c;
    }
    bool lead(FriendSearchUser u) => u.userId != selfId && posted(u);
    final reps = [
      for (final u in c.representatives)
        if (u.userId == selfId) u,
      for (final u in c.representatives)
        if (lead(u)) u,
      for (final u in c.representatives)
        if (u.userId != selfId && !lead(u)) u,
    ];
    return MapPresenceCluster(
      cellId: c.cellId,
      count: c.count,
      latitude: c.latitude,
      longitude: c.longitude,
      representatives: reps,
      memberCellIds: c.memberCellIds,
      knownMembers: c.knownMembers,
    );
  }

  static int _friendsFirstThenRank(FriendSearchUser a, FriendSearchUser b) {
    final af = a.relationship == FriendRequestStatus.friends;
    final bf = b.relationship == FriendRequestStatus.friends;
    if (af != bf) {
      return af ? -1 : 1;
    }
    final ar = a.rank;
    final br = b.rank;
    if (ar != null && br != null && ar != br) {
      return ar.compareTo(br);
    }
    if ((ar == null) != (br == null)) {
      return ar == null ? 1 : -1;
    }
    return (b.growth ?? 0).compareTo(a.growth ?? 0);
  }

  static List<MapPresenceCluster> _withoutSelfRepresentative(
    List<MapPresenceCluster> clusters,
    String selfId,
  ) {
    if (selfId.isEmpty) {
      return clusters;
    }
    var changed = false;
    final out = <MapPresenceCluster>[];
    for (final c in clusters) {
      if (!c.containsUser(selfId)) {
        out.add(c);
        continue;
      }
      changed = true;
      // The viewer's own pin re-joins below as a node of its own, so the
      // backend count must not carry "me" as well.
      out.add(
        MapPresenceCluster(
          cellId: c.cellId,
          count: c.count > 1 ? c.count - 1 : c.count,
          latitude: c.latitude,
          longitude: c.longitude,
          representatives: [
            for (final u in c.representatives)
              if (u.userId != selfId) u,
          ],
        ),
      );
    }
    return changed ? out : clusters;
  }

  static String _cellKey(double lat, double lng, double cellDegrees) {
    final qLat = (lat / cellDegrees).round();
    final qLng = (lng / cellDegrees).round();
    return '${qLat}_$qLng';
  }

  static FriendSearchUser toSearchUser(FriendLocation f) {
    final status = switch (f.relationship) {
      FriendRequestStatus.pendingSent => 'pending_sent',
      FriendRequestStatus.pendingReceived => 'pending_received',
      FriendRequestStatus.friends => 'accepted',
      FriendRequestStatus.none => 'none',
    };
    return FriendSearchUser(
      userId: f.userId,
      username: f.userId,
      name: f.name,
      avatar: f.avatar,
      avatarId: f.avatarId,
      avatarVersion: f.avatarVersion,
      avatarThumb: f.avatarThumb,
      avatarThumbId: f.avatarThumbId,
      pendingShadowId: f.pendingShadowId,
      requestStatus: status,
      friendRequestId: f.friendRequestId,
      latitude: f.latitude,
      longitude: f.longitude,
      growth: f.growth,
      isGenesisCompleted: f.isGenesisCompleted,
      genesisOnboardingStep: f.genesisOnboardingStep,
      challengeCount: f.challengeCount,
      hasLivePost: f.hasLivePost,
      rank: f.rank,
      wins: f.wins,
      losses: f.losses,
      isNpc: f.isNpc,
      isUserCreatedNpc: f.isUserCreatedNpc,
      npcCreatorId: f.npcCreatorId,
    );
  }
}

class _Node {
  _Node.cluster(MapPresenceCluster c)
    : cluster = c,
      solo = null,
      lat = c.latitude,
      lng = c.longitude,
      count = c.count < 1 ? 1 : c.count,
      reps = c.representatives;

  _Node.solo(FriendLocation f)
    : cluster = null,
      solo = f,
      lat = f.latitude,
      lng = f.longitude,
      count = 1,
      reps = [MapCoincidentGroups.toSearchUser(f)];

  final MapPresenceCluster? cluster;
  final FriendLocation? solo;
  final double lat;
  final double lng;
  final int count;
  final List<FriendSearchUser> reps;

  String get id => cluster?.cellId ?? solo?.userId ?? '';
}

/// A group being merged by drawn box: anchored at its first node's pixel
/// point, sized like the pile [MapClusterPileLayout] will draw for it.
class _Box {
  _Box(_Node first, this.x, this.y, this.worldPx, {int extraFaces = 0})
    : nodes = [first],
      _extraFaces = extraFaces {
    _add(first);
  }

  final List<_Node> nodes;
  final double x;
  final double y;

  /// Width of the whole world in px at this zoom.
  final double worldPx;
  final Set<String> _ids = {};
  var _count = 0;
  var _anonymousFaces = 0;

  /// A searched player drawn in this pile on top of its own faces.
  int _extraFaces;

  /// Most faces this pile may draw: lowered by [dropFace] when it would
  /// touch another backend pile.
  int faceCap = MapClusterConstants.maxVisibleAvatars;

  /// Anchored on a backend pile (those sort first, so a solo-anchored box
  /// never holds one).
  bool get isServerPile => nodes.first.cluster != null;

  int get _faces =>
      (_ids.length + _anonymousFaces + _extraFaces).clamp(1, faceCap);

  late double _left;
  late double _right;
  late double _height;

  void _add(_Node n) {
    _count += n.count;
    for (final u in n.reps) {
      if (u.userId.isNotEmpty) {
        _ids.add(u.userId);
      }
    }
    if (n.reps.isEmpty) {
      _anonymousFaces++;
    }
    _measure();
  }

  void _measure() {
    const base = WorldMarkerMetrics.worldMarkerBase;
    final faces = _faces;
    final (width, height) = faces == 1
        ? (base, base)
        : MapClusterPileLayout.drawnExtent(faces, base);
    _left = -width / 2;
    _right = width / 2;
    _height = height;
    if (_count > faces) {
      // "+N" sits to the right of the pile, feet-aligned.
      _right +=
          MapClusterPileLayout.gapPx + MapClusterConstants.moreBadgeWidthPx;
      _height = math.max(_height, MapClusterConstants.moreBadgeHeightPx);
    }
  }

  /// One face fewer (its person moves into "+N"). False at one face.
  bool dropFace() {
    final faces = _faces;
    if (faces <= 1) {
      return false;
    }
    faceCap = faces - 1;
    _measure();
    return true;
  }

  void absorb(_Box other) {
    // Two backend piles that could not fit side by side: one pile again,
    // drawn in full.
    if (isServerPile && other.isServerPile) {
      faceCap = MapClusterConstants.maxVisibleAvatars;
    }
    _extraFaces += other._extraFaces;
    for (final n in other.nodes) {
      nodes.add(n);
      _add(n);
    }
  }

  bool touches(_Box o) {
    const gap = MapClusterConstants.pileGapPx;
    // The shorter way round the world: 179.9° and -179.9° are neighbours.
    var dx = o.x - x;
    if (dx > worldPx / 2) {
      dx -= worldPx;
    } else if (dx < -worldPx / 2) {
      dx += worldPx;
    }
    final apartX = _left >= dx + o._right + gap || dx + o._left >= _right + gap;
    if (apartX) {
      return false;
    }
    // Feet on the anchor, faces above it (screen y grows downward).
    final apartY = y - _height >= o.y + gap || o.y - o._height >= y + gap;
    return !apartY;
  }
}
