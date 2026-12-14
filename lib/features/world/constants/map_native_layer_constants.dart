/// MapLibre symbol-layer IDs and ambient cache budget.
abstract final class MapNativeLayerConstants {
  MapNativeLayerConstants._();

  static const String soloSourceId = 'noa-map-solos';

  /// Local self avatar (and other players) have their own source + layer
  /// above the NPCs: `symbol-sort-key` alone did not keep NPCs under the big
  /// self avatar across map tiles on device. Players share the self layer so
  /// one standing in front of us is not hidden behind our avatar.
  static const String soloSelfSourceId = 'noa-map-solos-self-src';
  static const String soloSelfLayerId = 'noa-map-solos-self';
  static const String soloLayerId = 'noa-map-solos-symbols';

  /// Soft ground shadows under the solo pins (and under your own), drawn
  /// below every pin.
  static const String soloShadowLayerId = 'noa-map-solos-shadows';
  static const String soloSelfShadowLayerId = 'noa-map-solos-self-shadow';

  /// Feature property picking the solo source: [soloDepthSelf] or
  /// [soloDepthFront] (everything else).
  static const String soloDepthProperty = 'depthLayer';
  static const int soloDepthSelf = 1;
  static const int soloDepthFront = 2;

  static const String clusterSourceId = 'noa-map-clusters';
  static const String clusterLayerId = 'noa-map-clusters-symbols';

  /// Embryo style image when there is no avatar URL.
  static const String embryoFallbackImageId = 'noa-embryo-0';

  /// Loader style image while a network avatar decodes.
  static const String avatarLoaderImageId = 'noa-avatar-loader';

  /// Ambient tile cache cap. Tiles come from one far server (~1 s per new
  /// tile from India), so places already seen (a city you tapped into, the
  /// world view) stay on the phone and load at once next time.
  static const int ambientCacheMaxBytes = 160 * 1024 * 1024;

  /// Max edge (px) for MapLibre style images after high-quality decode scale.
  ///
  /// Must be ≥ Local self pin ([AvatarMapLayoutConstants.homeAvatarSize] /
  /// [MapClusterConstants.localSelfMarkerPx]) so `icon-size` 1.0 can draw the
  /// big Local "me" sprite. Peers use a smaller `icon-size` against this same
  /// bitmap. Full-res stays in [NoaAvatarCache]; only the map pin is downscaled.
  static const int iconDecodeMaxPx = 240;

  /// Alias of [iconDecodeMaxPx] for layout / icon-size helpers.
  static const int iconLayoutReferencePx = iconDecodeMaxPx;

  /// Added to a Global crowd face's avatar id in its picture cache key:
  /// build 117+ sends the 128 px picture, and an older 64 px one saved under
  /// the plain `avatarId@version` would otherwise never be replaced.
  static const String globalFaceKeySuffix = '#g';

  /// Longest edge (px) of a Global crowd face's style image: the size of
  /// the picture the server sends for it, so it is used as is. The Android
  /// map plugin decodes every style PNG scaled by the screen density (a
  /// 240 px image becomes an 840 px bitmap, ~2.8 MB, at 3.5×), and crowd
  /// faces are drawn at 44 px at most: at 128 px each takes ~0.8 MB and
  /// looks the same, as the picture has no more detail than that.
  static const int crowdFaceImagePx = 128;

  /// Cap on painted solo symbols.
  static const int maxPaintedSoloSymbols = 48;

  /// Cap on Global crowd faces (the server sends up to 150 for build 117+,
  /// a setting it can raise to 200). Faces in use are never evicted from
  /// the style, so this also bounds memory (see [crowdFaceImagePx]).
  static const int maxPaintedClusterSymbols = 200;

  /// Max cached MapLibre style images for network avatars (embryos/loader
  /// exempt); images in use are never evicted. Room for a busy Global view
  /// (the server sends up to 150 faces) plus the ones a zoom in adds, so
  /// zooming in and out does not drop and reload the same faces.
  static const int maxStyleAvatarImages = 160;

  static const List<String> hitTestLayerIds = [
    soloSelfLayerId,
    soloLayerId,
    clusterLayerId,
  ];
}
