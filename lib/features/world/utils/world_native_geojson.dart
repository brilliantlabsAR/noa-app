import 'dart:convert';
import 'dart:math' as math;

import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/world_marker_icon_cache.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';
import 'package:noa/features/world/utils/map_cluster_avatar_rules.dart';
import 'package:noa/features/world/utils/map_cluster_pile_layout.dart';
import 'package:noa/features/world/utils/map_crowd_layout.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/models/friend_search_user.dart';

/// The name label's text size (`text-size` in the symbol layout).
const double _labelTextPx = 11;

/// One symbol feature for GeoJSON + addImage.
class WorldNativeSymbolSpec {
  const WorldNativeSymbolSpec({
    required this.featureId,
    required this.userId,
    required this.latitude,
    required this.longitude,
    required this.imageId,
    required this.iconSize,
    required this.offsetX,
    required this.offsetY,
    required this.kind,
    required this.name,
    required this.selected,
    required this.avatar,
    this.sortKey = 0,
    this.cellId,
    this.hasNudge = false,
    this.depthLayer = MapNativeLayerConstants.soloDepthFront,
    this.imagePx = MapNativeLayerConstants.iconLayoutReferencePx,
  });

  final String featureId;
  final String userId;
  final double latitude;
  final double longitude;
  final String imageId;
  final double iconSize;
  final double offsetX;
  final double offsetY;
  final String kind; // solo | cluster
  final String name;
  final bool selected;
  final WorldMarkerAvatar avatar;
  final int sortKey;
  final String? cellId;
  final bool hasNudge;

  /// Which solo layer draws this pin (see [MapNativeLayerConstants]).
  final int depthLayer;

  /// Longest edge of [imageId]'s style image: [iconSize] is a share of it.
  final int imagePx;

  /// How big the pin is drawn (logical px).
  double get drawnPx => iconSize * imagePx;

  /// The same pin drawn with another style image of [imagePx] (its picture
  /// once that has been added to the map, or the loader in its place), at
  /// the same size on screen.
  WorldNativeSymbolSpec withImage(String imageId, {required int imagePx}) =>
      WorldNativeSymbolSpec(
        featureId: featureId,
        userId: userId,
        latitude: latitude,
        longitude: longitude,
        imageId: imageId,
        iconSize: imagePx > 0 ? drawnPx / imagePx : iconSize,
        imagePx: imagePx,
        offsetX: offsetX,
        offsetY: offsetY,
        kind: kind,
        name: name,
        selected: selected,
        avatar: avatar,
        sortKey: sortKey,
        cellId: cellId,
        hasNudge: hasNudge,
        depthLayer: depthLayer,
      );

  Map<String, Object?> toProperties() => {
    'userId': userId,
    'icon': imageId,
    'size': iconSize,
    'offsetX': offsetX,
    'offsetY': offsetY,
    // Data-driven icon-offset needs an array property. MapLibre multiplies
    // icon-offset by icon-size, so divide here to land on the layout pixels.
    'iconOffset': [
      iconSize > 0 ? offsetX / iconSize : offsetX,
      iconSize > 0 ? offsetY / iconSize : offsetY,
    ],
    // The name under it moves with it: text-offset is in ems of the 11 px
    // label text.
    'textOffset': [offsetX / _labelTextPx, 0.4 + offsetY / _labelTextPx],
    'kind': kind,
    'name': name,
    'selected': selected ? 1 : 0,
    'sortKey': sortKey,
    MapNativeLayerConstants.soloDepthProperty: depthLayer,
    if (cellId != null) 'cellId': cellId,
  };

  Map<String, Object?> toGeoJsonFeature() => {
    'type': 'Feature',
    'id': featureId,
    'properties': toProperties(),
    'geometry': {
      'type': 'Point',
      'coordinates': [longitude, latitude],
    },
  };
}

/// GeoJSON FeatureCollections for solo + cluster SymbolLayers.
abstract final class WorldNativeGeoJson {
  WorldNativeGeoJson._();

  /// `icon-size` is a fraction of the style bitmap (longest edge
  /// [MapNativeLayerConstants.iconDecodeMaxPx]). Not [worldMarkerBase]/32 —
  /// that blew up Home/Local NPCs. Bitmaps must be rasterized to decode max
  /// or small embryos paint as tiny Global pins.
  static double iconSizeForLogicalPx(double logicalPx) {
    final px = MapNativeLayerConstants.iconLayoutReferencePx.toDouble();
    if (px <= 0) {
      return 1.0;
    }
    return (logicalPx / px).clamp(0.15, 1.0);
  }

  /// [iconSizeForLogicalPx] for Global crowd faces, which may be smaller
  /// than its 0.15 floor (36 px); other pins keep that floor.
  static double crowdIconSize(
    double logicalPx, {
    int imagePx = MapNativeLayerConstants.iconLayoutReferencePx,
  }) {
    final px = imagePx.toDouble();
    if (px <= 0) {
      return 1.0;
    }
    return (logicalPx / px).clamp(0.08, 1.0);
  }

  /// A screen step ([dx], [dy] logical px) MapLibre can draw for an icon at
  /// [iconSize]. It keeps each icon corner as a 16-bit number of 1/32 px of
  /// the icon's own image, step included, so a long step on a small icon
  /// wraps and draws the picture stretched across the map. Kept well inside
  /// that: the image is up to [MapNativeLayerConstants.iconLayoutReferencePx]
  /// tall, drawn up from its feet.
  static bool offsetFits(double dx, double dy, double iconSize) {
    if (iconSize <= 0) {
      return dx == 0 && dy == 0;
    }
    const corner = MapNativeLayerConstants.iconLayoutReferencePx;
    const limit = _maxIconUnits - corner - _iconUnitsMargin;
    return dx.abs() / iconSize <= limit && dy.abs() / iconSize <= limit;
  }

  /// Largest icon corner MapLibre stores: 32767 / 32.
  static const double _maxIconUnits = 1023;

  /// Head room under [_maxIconUnits] (rounding, the selected face's size).
  static const double _iconUnitsMargin = 40;

  static String emptyCollection() =>
      jsonEncode({'type': 'FeatureCollection', 'features': <Object>[]});

  static String encode(List<WorldNativeSymbolSpec> specs) {
    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [for (final s in specs) s.toGeoJsonFeature()],
    });
  }

  static List<WorldNativeSymbolSpec> buildSoloSpecs({
    required List<FriendLocation> friends,
    required MapZoomLevel level,
    required String selfUserId,
    required String? selectedId,
    String? selectedHint,
    int maxPainted = MapNativeLayerConstants.maxPaintedSoloSymbols,
    double? viewerLat,
    double? viewerLng,
    double? cameraBearingDeg,
    Set<String> ownNpcIds = const {},

    /// Local: people standing in a place round you (`LocalPeerSlots`).
    /// They share your avatar's layer, and while any are there your avatar
    /// takes its depth order too: one in front draws over you, one behind
    /// is covered.
    Set<String> slottedIds = const {},

    /// Local NPCs in talking range, measured on real positions. Given, it is
    /// used for the `!` instead of measuring [friends], which may be drawn in
    /// a place round you, further out than they stand.
    Set<String>? inReachNpcIds,

    /// Local: screen x offsets for people fanned out of a pile away from you
    /// (`LocalStackFan`); the rest stand on their own spot.
    Map<String, double> offsetXById = const {},
  }) {
    if (friends.isEmpty) {
      return const [];
    }

    final ordered = List<FriendLocation>.from(friends);
    if (selectedId != null) {
      final i = ordered.indexWhere((f) => f.userId == selectedId);
      if (i >= 0 && i < ordered.length - 1) {
        ordered.add(ordered.removeAt(i));
      }
    }

    // Keep selected + self when capping.
    if (ordered.length > maxPainted) {
      final keep = <FriendLocation>[];
      final rest = <FriendLocation>[];
      for (final f in ordered) {
        final isSelf = selfUserId.isNotEmpty && f.userId == selfUserId;
        final isSel = selectedId != null && f.userId == selectedId;
        if (isSelf || isSel) {
          keep.add(f);
        } else {
          rest.add(f);
        }
      }
      ordered
        ..clear()
        ..addAll(keep)
        ..addAll(rest.take(maxPainted - keep.length));
    }

    final rankIndexById = WorldMarkerMetrics.rankIndexByUserId(ordered);
    return [
      for (final friend in ordered)
        () {
          final isSelected = selectedId == friend.userId;
          final isSelf = selfUserId.isNotEmpty && friend.userId == selfUserId;
          final avatarSize = WorldMarkerMetrics.avatarSize(
            level: level,
            friend: friend,
            isSelected: isSelected,
            all: ordered,
            isSelf: isSelf,
            rankIndexByUserId: rankIndexById,
            viewerLat: viewerLat,
            viewerLng: viewerLng,
            cameraBearingDeg: cameraBearingDeg,
          );
          // The player's freed shadow still being drawn: its shadow shape.
          final pendingShadow = friend.pendingShadowId;
          final avatar = pendingShadow != null
              ? WorldMarkerAvatar(
                  assetPath: waitingShadowAssetPath(pendingShadow),
                )
              : resolveWorldMarkerAvatar(
                  isGenesisCompleted: friend.isGenesisCompleted,
                  genesisOnboardingStep: friend.genesisOnboardingStep,
                  avatarUrl: friend.avatar,
                  avatarId: friend.avatarId,
                  avatarVersion: friend.avatarVersion,
                  userId: friend.userId,
                  isNpc: friend.isNpc,
                  npcSlug: friend.profileSlug ?? friend.name,
                  npcThumbUrl: friend.avatarThumb,
                  npcThumbId: friend.avatarThumbId,
                );
          // Local NPC within reach lights the same `!` as an invite.
          final hasNudge =
              !isSelf &&
              (mapMarkerHasNudge(
                    challengeCount: friend.challengeCount,
                    pendingChallengeId: friend.pendingChallengeId,
                    relationship: friend.relationship,
                  ) ||
                  (level == MapZoomLevel.local &&
                      (inReachNpcIds?.contains(friend.userId) ??
                          npcInReach(
                            npc: friend,
                            viewerLat: viewerLat,
                            viewerLng: viewerLng,
                            ownNpcIds: ownNpcIds,
                          ))));
          final imageId = WorldMarkerIconCache.imageIdFor(
            userId: friend.userId,
            avatar: avatar,
            hasNudge: hasNudge,
          );
          // avatarSize already has selected/self scales → icon-size.
          // icon-anchor is bottom — geo point = feet, not sprite center.
          final iconSize = iconSizeForLogicalPx(avatarSize);
          return WorldNativeSymbolSpec(
            featureId: 'solo-${friend.userId}',
            userId: friend.userId,
            latitude: friend.latitude,
            longitude: friend.longitude,
            imageId: imageId,
            iconSize: iconSize,
            offsetX: level == MapZoomLevel.local
                ? (offsetXById[friend.userId] ?? 0)
                : 0,
            offsetY: 0,
            kind: 'solo',
            // The selected pin's label can carry a second line (e.g. "Walk
            // 21 m closer") in place of a toast.
            name: isSelected && selectedHint != null && selectedHint.isNotEmpty
                ? '${friend.name}\n$selectedHint'
                : (pendingShadow != null
                      ? '${friend.name}\nTaking shape…'
                      : friend.name),
            // The label layer draws selected names only; the player's freed
            // shadow still being drawn always shows "Taking shape…".
            selected: isSelected || pendingShadow != null,
            avatar: avatar,
            sortKey: WorldMarkerMetrics.depthSortKey(
              latitude: friend.latitude,
              selected: isSelected,
              isSelf:
                  isSelf && level == MapZoomLevel.local && slottedIds.isEmpty,
              longitude: level == MapZoomLevel.local ? friend.longitude : null,
              viewerLat: viewerLat,
              viewerLng: viewerLng,
              cameraBearingDeg: cameraBearingDeg,
            ),
            hasNudge: hasNudge,
            // Local: NPCs go under our big avatar; players share its layer
            // and keep the depth order (one standing in front stays in
            // front — under the self layer they vanished behind it).
            depthLayer:
                (isSelf ||
                        !friend.isNpc ||
                        slottedIds.contains(friend.userId)) &&
                    level == MapZoomLevel.local
                ? MapNativeLayerConstants.soloDepthSelf
                : MapNativeLayerConstants.soloDepthFront,
          );
        }(),
    ];
  }

  static List<WorldNativeSymbolSpec> buildClusterSpecs({
    required List<MapPresenceCluster> clusters,
    required String? selectedId,
    FriendSearchUser? injectUser,
    String? injectCellId,
    Set<String> nudgeUserIds = const {},
    int maxPainted = MapNativeLayerConstants.maxPaintedClusterSymbols,
  }) {
    final out = <WorldNativeSymbolSpec>[];
    const base = WorldMarkerMetrics.worldMarkerBase;

    for (final cluster in clusters) {
      if (out.length >= maxPainted) {
        break;
      }
      final inject =
          (injectUser != null &&
              injectCellId != null &&
              injectCellId == cluster.cellId)
          ? injectUser
          : null;
      final visible = MapClusterAvatarRules.visibleAvatars(
        cluster: cluster,
        selectedUserId: selectedId,
        injectSelected: inject,
        maxSlots: MapClusterAvatarRules.maxVisibleForTier(cluster.tier),
      );
      if (visible.isEmpty) {
        continue;
      }

      final n = visible.length;
      final sizes = MapClusterPileLayout.sizesFor(n, base);
      final xs = MapClusterPileLayout.offsetXs(sizes);
      final ys = MapClusterPileLayout.offsetYs(sizes, base);

      for (var i = 0; i < n; i++) {
        if (out.length >= maxPainted) {
          break;
        }
        final user = visible[i];
        final isSelected = selectedId == user.userId;
        final pendingShadow = user.pendingShadowId;
        final avatar = _faceAvatar(user);
        final hasNudge = _faceHasNudge(user, nudgeUserIds);
        final imageId = WorldMarkerIconCache.imageIdFor(
          userId: user.userId,
          avatar: avatar,
          hasNudge: hasNudge,
        );
        final logical = isSelected
            ? sizes[i] * MapClusterConstants.worldSelectedScale
            : sizes[i];
        final iconSize = iconSizeForLogicalPx(logical);
        out.add(
          WorldNativeSymbolSpec(
            featureId: 'cluster-${cluster.cellId}-${user.userId}',
            userId: user.userId,
            latitude: cluster.latitude,
            longitude: cluster.longitude,
            imageId: imageId,
            iconSize: iconSize,
            offsetX: xs[i],
            offsetY: ys[i],
            kind: 'cluster',
            // Same as a solo pin: the freed shadow still being drawn keeps
            // its "Taking shape…" label inside a pile too.
            name: pendingShadow != null
                ? '${user.displayName}\nTaking shape…'
                : user.displayName,
            selected: isSelected || pendingShadow != null,
            avatar: avatar,
            sortKey: MapClusterPileLayout.sortKeyForIndex(i),
            cellId: cluster.cellId,
            hasNudge: hasNudge,
          ),
        );
      }
    }
    return out;
  }

  /// A Global face's picture: the waiting shadow, else its avatar.
  /// [globalLane] keeps Global crowd faces' pictures under their own cache
  /// key ([MapNativeLayerConstants.globalFaceKeySuffix]).
  static WorldMarkerAvatar _faceAvatar(
    FriendSearchUser user, {
    bool globalLane = false,
  }) {
    final pendingShadow = user.pendingShadowId;
    if (pendingShadow != null) {
      return WorldMarkerAvatar(
        assetPath: waitingShadowAssetPath(pendingShadow),
      );
    }
    final rawId = user.avatarId?.trim() ?? '';
    return resolveWorldMarkerAvatar(
      isGenesisCompleted: user.isGenesisCompleted,
      genesisOnboardingStep: user.genesisOnboardingStep,
      avatarUrl: user.avatar,
      avatarId: globalLane && rawId.isNotEmpty && !user.isNpc
          ? '$rawId${MapNativeLayerConstants.globalFaceKeySuffix}'
          : user.avatarId,
      avatarVersion: user.avatarVersion,
      userId: user.userId,
      isNpc: user.isNpc,
      npcSlug: npcMapAvatarSlug(
        avatarName: user.avatarName,
        username: user.username,
        userId: user.userId,
      ),
      npcThumbUrl: user.avatarThumb,
      npcThumbId: user.avatarThumbId,
    );
  }

  /// Same `!` as solos; session challenge overrides reach piles too.
  static bool _faceHasNudge(FriendSearchUser user, Set<String> nudgeUserIds) {
    return nudgeUserIds.contains(user.userId) ||
        mapMarkerHasNudge(
          relationship: user.relationship,
          challengeCount: user.challengeCount,
        );
  }

  /// Global crowd ([MapCrowdLayout]): one symbol per face, at its block's
  /// size. Kind `cluster`, so taps and the card work as for pile faces.
  static List<WorldNativeSymbolSpec> buildCrowdSpecs({
    required MapCrowdPlacement placement,
    required String? selectedId,
    Set<String> nudgeUserIds = const {},
  }) {
    final faces = <WorldNativeSymbolSpec>[];
    for (final f in placement.faces) {
      final user = f.user;
      final isSelected = selectedId == user.userId;
      final pendingShadow = user.pendingShadowId;
      // Only faces the server sent in a pile carry the 128 px picture; a
      // friend sent on their own keeps their usual picture and key.
      final avatar = _faceAvatar(user, globalLane: f.cellId != null);
      final hasNudge = _faceHasNudge(user, nudgeUserIds);
      final logical = isSelected
          ? f.sizePx * MapClusterConstants.worldSelectedScale
          : f.sizePx;
      // The feature stands on its person's point and the face is drawn its
      // step aside, as a screen offset: zooming keeps every face beside its
      // person instead of sliding it away. A step too long for MapLibre
      // ([offsetFits]) stands at its spot instead. Checked as a full-size
      // image, so it holds for the loader drawn in its place too.
      final imagePx = WorldMarkerIconCache.imagePxFor(avatar);
      final iconSize = crowdIconSize(logical, imagePx: imagePx);
      final dx = f.offsetX;
      final dy = f.offsetY;
      final stepped = offsetFits(dx, dy, crowdIconSize(logical));
      faces.add(
        WorldNativeSymbolSpec(
          featureId: 'crowd-${user.userId}',
          userId: user.userId,
          latitude: stepped ? f.latitude : f.spotLatitude,
          longitude: stepped ? f.longitude : f.spotLongitude,
          imageId: WorldMarkerIconCache.imageIdFor(
            userId: user.userId,
            avatar: avatar,
            hasNudge: hasNudge,
          ),
          iconSize: iconSize,
          imagePx: imagePx,
          offsetX: stepped ? dx : 0,
          offsetY: stepped ? dy : 0,
          kind: 'cluster',
          name: pendingShadow != null
              ? '${user.displayName}\nTaking shape…'
              : user.displayName,
          // Faces stand a few px apart, so a name shows only on the face
          // you selected (a waiting shadow's "Taking shape…" too); that
          // one, a little bigger, draws over its neighbours until you let
          // go of it.
          selected: isSelected,
          avatar: avatar,
          sortKey: isSelected ? 1 : 0,
          cellId: f.cellId,
          hasNudge: hasNudge,
        ),
      );
    }
    return faces;
  }

  /// Global crowd: each full block's "+N" group marker, a circle the size
  /// of its block's faces standing in a spot of its own (it stands for the
  /// people not drawn, not for anyone shown). Its `cellId` names the
  /// block's pile ([MapCrowdPlacement.pileIdFor]).
  static List<WorldNativeSymbolSpec> buildCrowdMoreSpecs({
    required MapCrowdPlacement placement,
  }) {
    final out = <WorldNativeSymbolSpec>[];
    for (final b in placement.blocks.values) {
      final m = b.marker;
      if (m == null || b.more <= 0) {
        continue;
      }
      // "Show more", no count.
      const label = MapMoreBadge.moreLabel;
      final pileId = MapCrowdPlacement.pileIdFor(b.id);
      final iconSize =
          MapMoreBadge.iconSize *
          m.sizePx *
          MapClusterConstants.crowdMoreBadgeScale /
          MapClusterConstants.moreBadgeWidthPx;
      final lift = m.sizePx * (1 - _markerShare) / 2;
      final stepped = offsetFits(m.offsetX, m.offsetY - lift, iconSize);
      out.add(
        WorldNativeSymbolSpec(
          featureId: 'more-$pileId',
          userId: '${MapMoreBadge.userIdPrefix}$pileId',
          latitude: stepped ? m.latitude : m.spotLatitude,
          longitude: stepped ? m.longitude : m.spotLongitude,
          imageId: MapMoreBadge.imageIdFor(label),
          iconSize: iconSize,
          offsetX: stepped ? m.offsetX : 0,
          offsetY: stepped ? m.offsetY - lift : -lift,
          kind: MapMoreBadge.kind,
          name: label,
          selected: false,
          avatar: const WorldMarkerAvatar(
            assetPath: 'assets/images/embryo/stage_0.png',
          ),
          sortKey: 0,
          cellId: pileId,
        ),
      );
    }
    return out;
  }

  /// The marker circle is this share of its spot (a face's square).
  static const double _markerShare = MapClusterConstants.crowdMoreBadgeScale;

  /// One "+N" circle per pile that holds more people than [faceSpecs] draw
  /// for it, feet-aligned just right of its right-most face. Piles the
  /// paint cap left without faces get none.
  static List<WorldNativeSymbolSpec> buildMoreBadgeSpecs({
    required List<MapPresenceCluster> clusters,
    required List<WorldNativeSymbolSpec> faceSpecs,
  }) {
    final faces = <String, int>{};
    final rightEdge = <String, double>{};
    for (final s in faceSpecs) {
      final cellId = s.cellId;
      if (cellId == null) {
        continue;
      }
      faces[cellId] = (faces[cellId] ?? 0) + 1;
      final half = s.drawnPx / 2;
      final right = s.offsetX + half;
      final prev = rightEdge[cellId];
      if (prev == null || right > prev) {
        rightEdge[cellId] = right;
      }
    }
    final out = <WorldNativeSymbolSpec>[];
    for (final cluster in clusters) {
      final drawn = faces[cluster.cellId];
      if (drawn == null) {
        continue;
      }
      final hidden = cluster.count - drawn;
      if (hidden <= 0) {
        continue;
      }
      const label = MapMoreBadge.moreLabel;
      out.add(
        WorldNativeSymbolSpec(
          featureId: 'more-${cluster.cellId}',
          userId: '${MapMoreBadge.userIdPrefix}${cluster.cellId}',
          latitude: cluster.latitude,
          longitude: cluster.longitude,
          imageId: MapMoreBadge.imageIdFor(label),
          iconSize: MapMoreBadge.iconSize,
          offsetX:
              rightEdge[cluster.cellId]! +
              MapClusterPileLayout.gapPx +
              MapClusterConstants.moreBadgeWidthPx / 2,
          offsetY: 0,
          kind: MapMoreBadge.kind,
          name: label,
          selected: false,
          avatar: const WorldMarkerAvatar(
            assetPath: 'assets/images/embryo/stage_0.png',
          ),
          // In front of the pile's faces.
          sortKey: MapClusterConstants.maxVisibleAvatars + 1,
          cellId: cluster.cellId,
        ),
      );
    }
    return out;
  }

  /// Local: the "+N" for people inside the circle round you past its six
  /// places, feet-aligned just right of the circle on screen (as Global's
  /// sits right of its pile). Null when nobody is hidden.
  ///
  /// Placed on the map [localMoreDistancePx] to the right of the centre for
  /// [cameraBearingDeg], not pushed there with an icon offset: MapLibre
  /// keeps an icon's offset, before icon-size scaling, in 16 bits, and the
  /// badge's small icon-size made this distance overflow and wrap round, so
  /// it drew under your own feet. It must be rebuilt when the map turns.
  /// Without [zoom] it stays on the centre.
  static WorldNativeSymbolSpec? buildLocalMoreSpec({
    required ({double lat, double lng})? center,
    required int hidden,
    double? zoom,
    double cameraBearingDeg = 0,
  }) {
    if (center == null || hidden <= 0) {
      return null;
    }
    var lat = center.lat;
    var lng = center.lng;
    if (zoom != null && zoom.isFinite) {
      const metersPerDeg = 111320.0;
      final cosLat = math.cos(lat * math.pi / 180).abs().clamp(0.01, 1.0);
      final metersPerPx =
          40075016.686 * cosLat / (512 * math.pow(2.0, zoom.clamp(0.0, 22.0)));
      final meters = localMoreDistancePx * metersPerPx;
      // Screen right is a quarter turn clockwise from where the map faces.
      // Across the view, so the map's tilt does not shorten it.
      final rad = (cameraBearingDeg + 90) * math.pi / 180;
      lat += meters * math.cos(rad) / metersPerDeg;
      lng += meters * math.sin(rad) / (metersPerDeg * cosLat);
    }
    const label = MapMoreBadge.moreLabel;
    return WorldNativeSymbolSpec(
      featureId: 'more-${LocalPeerSlots.pileCellId}',
      userId: '${MapMoreBadge.userIdPrefix}${LocalPeerSlots.pileCellId}',
      latitude: lat,
      longitude: lng,
      imageId: MapMoreBadge.imageIdFor(label),
      iconSize: MapMoreBadge.iconSize,
      offsetX: 0,
      offsetY: 0,
      kind: MapMoreBadge.kind,
      name: label,
      selected: false,
      avatar: const WorldMarkerAvatar(
        assetPath: 'assets/images/embryo/stage_0.png',
      ),
      sortKey: MapClusterConstants.maxVisibleAvatars + 1,
      cellId: LocalPeerSlots.pileCellId,
    );
  }

  /// How far right of the Local centre the "+N" stands: past anyone in a
  /// place round you, with a small gap.
  static const double localMoreDistancePx =
      LocalPeerSlots.outerRadiusPx +
      WorldMarkerMetrics.localMarkerBase / 2 +
      MapClusterPileLayout.gapPx +
      MapClusterConstants.moreBadgeWidthPx / 2;
}
