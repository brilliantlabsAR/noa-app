import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';

/// Pure sizing / hit-test math for world map markers (no state, no widgets).
abstract final class WorldMarkerMetrics {
  WorldMarkerMetrics._();

  /// Local-level avatar base size (px).
  static const double localMarkerBase = 72;

  /// World/Global avatar base size (px) — self pin on Global.
  ///
  /// Other people stay in this size family ([worldPeerMinPx]–base), not a
  /// scaled-up 72px pin and not a 70% rank collapse.
  static const double worldMarkerBase = 48;

  /// Smallest Global peer pin (px). 2–4px under [worldMarkerBase].
  static const double worldPeerMinPx = 44;

  /// Rank step between Global peers (px): 48, 46, 44.
  static const double worldPeerStepPx = 2;

  /// Native SymbolLayer self pin: hatched users on every rung; embryo only on
  /// Global so Local keeps the 240px Flutter hero until hatch.
  static bool paintsNativeSelfMarker({
    required bool exposeHatchedAvatar,
    required MapZoomLevel level,
  }) {
    if (exposeHatchedAvatar) {
      return true;
    }
    return level == MapZoomLevel.global;
  }

  /// Rank-tiered marker size for [level]. Selected always gets the largest
  /// tier. On Global, self is [worldMarkerBase]; others stay 44–48px.
  /// Precompute rank tiers once per marker-set build (avoids O(n² log n)).
  static Map<String, int> rankIndexByUserId(List<FriendLocation> all) {
    final ranked = List<FriendLocation>.from(all)
      ..sort((a, b) {
        final ar = a.rank;
        final br = b.rank;
        if (ar == null && br == null) {
          return 0;
        }
        if (ar == null) {
          return 1;
        }
        if (br == null) {
          return -1;
        }
        return ar.compareTo(br);
      });
    final out = <String, int>{};
    for (var i = 0; i < ranked.length; i++) {
      out[ranked[i].userId] = i;
    }
    return out;
  }

  static double avatarSize({
    required MapZoomLevel level,
    required FriendLocation friend,
    required bool isSelected,
    required List<FriendLocation> all,
    bool isSelf = false,
    Map<String, int>? rankIndexByUserId,
    double? viewerLat,
    double? viewerLng,
    double? cameraBearingDeg,
  }) {
    final base = switch (level) {
      MapZoomLevel.local => localMarkerBase,
      MapZoomLevel.global => worldMarkerBase,
    };

    if (isSelf) {
      if (level == MapZoomLevel.local) {
        return MapClusterConstants.localSelfMarkerPx;
      }
      final selfBase = base * MapClusterConstants.worldSelfMarkerScale;
      if (isSelected) {
        return selfBase * MapClusterConstants.worldSelectedScale;
      }
      return selfBase;
    }

    // Focused / first-tap — modest bump (never the old 240px Flutter hero).
    if (isSelected) {
      return base *
          (level == MapZoomLevel.global
              ? MapClusterConstants.worldSelectedScale
              : MapClusterConstants.localSelectedScale);
    }

    final indexMap =
        rankIndexByUserId ?? WorldMarkerMetrics.rankIndexByUserId(all);
    final index = indexMap[friend.userId];
    final tier = index ?? all.length;

    // Global others: 48 / 46 / 44 — same look as self, a few px less at most.
    if (level == MapZoomLevel.global) {
      return (base - tier * worldPeerStepPx).clamp(worldPeerMinPx, base);
    }

    // Local peers with a known viewer + heading: size is screen depth only,
    // so a nearer (lower) pin is never smaller than a farther one.
    if (viewerLat != null && viewerLng != null && cameraBearingDeg != null) {
      return base *
          perspectiveScale(
            viewerLat: viewerLat,
            viewerLng: viewerLng,
            peerLat: friend.latitude,
            peerLng: friend.longitude,
            cameraBearingDeg: cameraBearingDeg,
          );
    }

    // No viewer yet: taper ~8% per rank, floor at 70% of local base.
    return base * (1.0 - tier * 0.08).clamp(0.70, 1.0);
  }

  /// Planar metres between two points — the Local map spans well under a
  /// kilometre, so the flat-earth error is centimetres.
  static double metersBetween({
    required double viewerLat,
    required double viewerLng,
    required double peerLat,
    required double peerLng,
  }) {
    const metersPerDeg = 111320.0;
    final cosLat = math.cos(viewerLat * math.pi / 180).abs().clamp(0.01, 1.0);
    final east = (peerLng - viewerLng) * metersPerDeg * cosLat;
    final north = (peerLat - viewerLat) * metersPerDeg;
    return math.sqrt(east * east + north * north);
  }

  /// Signed metres from viewer to peer along the camera heading (positive =
  /// ahead / up the pitched map, negative = behind / below the viewer).
  static double forwardMeters({
    required double viewerLat,
    required double viewerLng,
    required double peerLat,
    required double peerLng,
    required double cameraBearingDeg,
  }) {
    const metersPerDeg = 111320.0;
    final cosLat = math.cos(viewerLat * math.pi / 180).abs().clamp(0.01, 1.0);
    final east = (peerLng - viewerLng) * metersPerDeg * cosLat;
    final north = (peerLat - viewerLat) * metersPerDeg;
    final rad = cameraBearingDeg * math.pi / 180;
    return east * math.sin(rad) + north * math.cos(rad);
  }

  /// Local peer depth scale: level with or behind the viewer →
  /// [MapMotionConstants.perspectiveNearScale]; shrinks linearly to
  /// [MapMotionConstants.perspectiveFarScale] at
  /// [MapMotionConstants.perspectiveFarMeters] ahead and stays there.
  static double perspectiveScale({
    required double viewerLat,
    required double viewerLng,
    required double peerLat,
    required double peerLng,
    required double cameraBearingDeg,
  }) {
    final ahead = forwardMeters(
      viewerLat: viewerLat,
      viewerLng: viewerLng,
      peerLat: peerLat,
      peerLng: peerLng,
      cameraBearingDeg: cameraBearingDeg,
    );
    final t = (ahead / MapMotionConstants.perspectiveFarMeters).clamp(0.0, 1.0);
    return MapMotionConstants.perspectiveNearScale +
        (MapMotionConstants.perspectiveFarScale -
                MapMotionConstants.perspectiveNearScale) *
            t;
  }

  /// Local: feet at bottom of box; extra height above for name pill so labels
  /// do not draw under PersistentAvatarLayer at screen center.
  /// Global: hit box matches the sprite pixel size — no fat invisible padding
  /// that steals taps meant for neighboring pins.
  static Size hitSize(double avatarSize, {required bool feetAnchored}) {
    if (feetAnchored) {
      // Name label clearance above marker (~36 px) for hit padding.
      const nameAbove = 36.0;
      return Size(avatarSize + 28, avatarSize + nameAbove);
    }
    // Global sprites are ~32px — pad so taps remain reliable on dense pixels.
    const pad = 28.0;
    return Size(avatarSize + pad, avatarSize + pad);
  }

  /// Degrees within which two Global solo sprites overlap on screen at [zoom],
  /// so [MapCoincidentGroups] folds them into a pile instead of overdrawing.
  static double soloFoldDegreesForZoom(double zoom) {
    const overlapFraction = 0.75;
    // 512 px tiles — the same world width MapViewportConstants derives zoom
    // from. 256 doubled the radius, folding pins a full sprite apart.
    const tilePx = 512.0;
    final clamped = zoom.clamp(1.0, 20.0);
    final degPerPx = 360.0 / (tilePx * math.pow(2.0, clamped));
    return worldMarkerBase * overlapFraction * degPerPx;
  }

  /// Squared tap radius (degrees²) around a marker at the given camera zoom.
  ///
  /// Used only to suppress “clear selection” on native map clicks that land
  /// on/near a Flutter marker. Kept ~half the sprite so empty-map taps a
  /// short distance away still deselect instead of being swallowed.
  static double tapRadiusSqForZoom(double zoom) {
    const markerPx =
        worldMarkerBase * MapClusterConstants.worldSelfMarkerScale * 0.55;
    final clamped = zoom.clamp(1.0, 20.0);
    final tapRadius = (markerPx * 360.0) / (256.0 * math.pow(2.0, clamped));
    return tapRadius * tapRadius;
  }

  /// Squared degree distance between a marker and a map click.
  static double distSqFromClick(FriendLocation f, double lat, double lon) {
    final dLat = f.latitude - lat;
    final dLon = f.longitude - lon;
    return dLat * dLat + dLon * dLon;
  }

  /// Screen [Rect] for a map marker with [Alignment.bottomCenter]/[center].
  ///
  /// [foot] is [MapController.toScreenLocations] for the marker's geographic
  /// point (the planted feet / pin tip).
  static Rect markerScreenRect({
    required Offset foot,
    required Size size,
    Alignment alignment = Alignment.bottomCenter,
  }) {
    final left = foot.dx - size.width / 2 * (alignment.x + 1);
    final top = foot.dy - size.height / 2 * (alignment.y + 1);
    return Rect.fromLTWH(left, top, size.width, size.height);
  }

  /// MapLibre `symbol-sort-key` (lower draws first, i.e. behind).
  ///
  /// Selected is always on top, then the Local self avatar ([isSelf]) so
  /// peers never pass over the hero while the compass turns. With a viewer +
  /// heading, peers are depth-ordered (nearer the bottom draws on top);
  /// without them, north-up fallback where higher latitude draws behind.
  ///
  /// Keys are stored as float32 by MapLibre, so peer keys stay whole numbers
  /// below 2^24 (exact) — near-1e9 keys rounded and let close pins tie.
  static int depthSortKey({
    required double latitude,
    required bool selected,
    bool isSelf = false,
    double? longitude,
    double? viewerLat,
    double? viewerLng,
    double? cameraBearingDeg,
  }) {
    if (selected) {
      return 2_000_000_000;
    }
    if (isSelf) {
      return 1_900_000_000;
    }
    if (longitude != null &&
        viewerLat != null &&
        viewerLng != null &&
        cameraBearingDeg != null) {
      final ahead = forwardMeters(
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        peerLat: latitude,
        peerLng: longitude,
        cameraBearingDeg: cameraBearingDeg,
      );
      // 1 m resolution; ±1 000 km around the viewer stays in range.
      return (1_000_000 - ahead).round().clamp(0, 16_000_000);
    }
    return ((90.0 - latitude) * 10000.0).round().clamp(0, 1_900_000_000);
  }
}
