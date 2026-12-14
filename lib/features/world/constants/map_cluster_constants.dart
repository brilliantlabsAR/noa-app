/// Global cluster visuals (same-pin piles).
///
/// Backend owns `count` + `representatives`; we only lay out the pile/duo.
/// Exact-GPS solos fold via [MapCoincidentGroups]. Tap: select, then profile.
abstract final class MapClusterConstants {
  MapClusterConstants._();

  /// Max avatars drawn inside one cluster marker (rules: up to 5).
  static const int maxVisibleAvatars = 5;

  /// Tier thresholds by area [MapPresenceCluster.count].
  static const int pairMaxCount = 50;
  static const int cityMaxCount = 100;

  /// Extra zoom when focusing a searched/selected friend on World/Global.
  static const double selectedFriendFocusZoom = 6.5;

  /// Size ladder vs [baseSize]; index 0 is the lead face.
  ///
  /// Chart: the top-ranked figure is clearly the biggest, satellites step
  /// down. Against [WorldMarkerMetrics.worldMarkerBase] (48px) this is
  /// 48 / 34 / 30 / 27 / 25 — small enough that a packed, non-overlapping
  /// pile stays close to one backend cell width at the Global rung.
  static const List<double> avatarSizeScales = [1.0, 0.70, 0.62, 0.56, 0.52];

  /// Self pin scale on Global (same 48px family as peers).
  static const double worldSelfMarkerScale = 1.0;

  /// Local self pin height in logical px (matches Home hero turtle).
  /// Global is untouched ([worldMarkerBase] × [worldSelfMarkerScale]).
  static const double localSelfMarkerPx = 240;

  /// @nodoc kept for call sites that still think in scale vs [localMarkerBase].
  static const double localSelfMarkerScale = localSelfMarkerPx / 72;

  /// First-tap / search highlight on Global vs base size.
  static const double worldSelectedScale = 1.22;

  /// First-tap highlight on Local vs [WorldMarkerMetrics.localMarkerBase].
  static const double localSelectedScale = 1.28;

  /// Max distance (m) to attach a searched user into the nearest cluster.
  static const double searchInjectMaxMeters = 85000;

  /// Exact-GPS coincident cell (~110 m). Same pin → standing group.
  static const double globalScreenOverlapDegrees = 0.001;

  /// Smallest on-screen gap (px) kept between two Global piles; closer than
  /// this and [MapCoincidentGroups] merges them.
  static const double pileGapPx = 4;

  /// Global crowd ([MapCrowdLayout]): each block draws all its avatars at
  /// the biggest of these sizes (px) at which everyone in it fits; a block
  /// full even at the last one shows the "more" marker (28 px smallest: 20
  /// read as too small). A little smaller than pins (48).
  static const List<double> crowdBlockFacePx = [44, 38, 32, 28];

  /// Gap (px) between two crowd faces, packed tight on the Global view.
  /// Faces still never touch.
  static const double crowdGapPx = 2;

  /// "+N" dot beside a pile that holds more people than it draws: round
  /// and no bigger than the pile's smallest face, so it never outweighs
  /// the avatars.
  static const double moreBadgeWidthPx = 26;
  static const double moreBadgeHeightPx = 26;

  /// A Global crowd "+N" marker's circle as a share of its spot (a face's
  /// square): a little smaller than the faces round it.
  static const double crowdMoreBadgeScale = 0.8;
}
