import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:logging/logging.dart';
import 'package:maplibre/maplibre.dart';
import 'package:noa/features/posts/providers/post_map_bubbles_provider.dart';
import 'package:noa/features/world/constants/map_post_bubble_constants.dart';
import 'package:noa/features/world/utils/map_post_bubble_icon.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';

final _log = Logger('WorldPostBubbles');

/// Posts & Chat speech bubbles on the map: one native GeoJSON source and two
/// symbol layers above the avatars.
///
/// - Full bubbles never overlap each other (`icon-allow-overlap: false`);
///   when two collide, the one with the lower sort key wins (mine, then
///   friends, then newest).
/// - A mini 💬 sits under each full bubble in its own layer; it is hidden
///   by its own full bubble, and shows only where the full one lost a
///   collision, so a crowded spot still says "someone posted here".
///
/// Avatars ignore placement, so bubbles may float over faces but never over
/// each other.
class WorldPostBubbleLayer {
  static const String sourceId = 'noa-posts';
  static const String fullLayerId = 'noa-posts-full';
  static const String miniLayerId = 'noa-posts-mini';
  static const List<String> hitLayerIds = [fullLayerId, miniLayerId];

  static const int maxBubbles = MapPostBubbleConstants.maxBubbles;

  StyleController? _style;
  bool _ready = false;
  int _gen = 0;

  /// Image ids on the style, by draw key.
  final Map<String, String> _imagesByKey = {};
  final Set<String> _miniOnStyle = {};
  List<PostMapBubble> _last = const [];
  double _lastLift = 0;
  Map<String, (double, double)> _lastShiftById = const {};
  bool _hidden = false;

  /// Updates run one after another; a newer request while one runs is
  /// applied right after it (the latest wins).
  Future<void>? _running;
  bool _dirty = false;

  Future<void> attachStyle(StyleController style) async {
    _style = style;
    _ready = false;
    _imagesByKey.clear();
    _miniOnStyle.clear();
    try {
      await style.sources.add(
        GeoJsonSource.data(
          id: sourceId,
          data: GeoJsonData.text(_encode(const [], 0, const {})),
        ),
      );
      await style.layers.add(
        StyleLayer.fromJson(const {
          'id': miniLayerId,
          'type': 'symbol',
          'source': sourceId,
          'layout': {
            'icon-image': ['get', 'mini'],
            'icon-size': 1 / MapPostBubbleIcon.scale,
            'icon-anchor': 'bottom',
            'icon-offset': ['get', 'offset'],
            'icon-allow-overlap': false,
            'icon-ignore-placement': false,
            'icon-padding': 1,
            'symbol-sort-key': ['get', 'sortKey'],
          },
        }),
      );
      await style.layers.add(
        StyleLayer.fromJson(const {
          'id': fullLayerId,
          'type': 'symbol',
          'source': sourceId,
          'layout': {
            'icon-image': ['get', 'full'],
            'icon-size': 1 / MapPostBubbleIcon.scale,
            'icon-anchor': 'bottom',
            'icon-offset': ['get', 'offset'],
            'icon-allow-overlap': false,
            'icon-ignore-placement': false,
            'icon-padding': 2,
            'symbol-sort-key': ['get', 'sortKey'],
          },
        }),
      );
      _ready = true;
    } catch (e, st) {
      // Already there (style reused): carry on.
      _log.fine('post bubble layers not added', e, st);
      _ready = true;
    }
    if (_last.isNotEmpty) {
      // Not awaited: the map must not wait for bubble pictures.
      unawaited(
        update(
          _last,
          liftPx: _lastLift,
          shiftByPostId: _lastShiftById,
          hidden: _hidden,
        ),
      );
    }
  }

  void detachStyle() {
    _gen++;
    _style = null;
    _ready = false;
    _imagesByKey.clear();
    _miniOnStyle.clear();
  }

  /// Draws [bubbles]; [liftPx] (logical) raises them above the avatar's
  /// head at that zoom; [shiftByPostId] instead places a bubble (x right,
  /// lift up, logical px) over a face drawn beside its point or of another
  /// size.
  /// [hidden]: an overlay owns the screen; the bubbles go but their
  /// pictures stay for when it closes. An empty [bubbles] (nothing to show)
  /// frees the pictures.
  Future<void> update(
    List<PostMapBubble> bubbles, {
    required double liftPx,
    Map<String, (double, double)> shiftByPostId = const {},
    bool hidden = false,
  }) {
    if (hidden && !_hidden) {
      // Stop a draw in progress: it must not flash over the overlay.
      _gen++;
    }
    _hidden = hidden;
    _last = bubbles;
    _lastLift = liftPx;
    _lastShiftById = shiftByPostId;
    _dirty = true;
    return _running ??= _pump();
  }

  Future<void> _pump() async {
    try {
      while (_dirty) {
        _dirty = false;
        await _apply(
          _hidden ? const [] : _last,
          _lastLift,
          _lastShiftById,
          hidden: _hidden,
        );
      }
    } finally {
      _running = null;
    }
  }

  Future<void> _apply(
    List<PostMapBubble> bubbles,
    double liftPx,
    Map<String, (double, double)> shiftByPostId, {
    required bool hidden,
  }) async {
    final style = _style;
    if (style == null || !_ready) {
      return;
    }
    if (hidden) {
      // Hidden (an overlay is open): clear the source but keep the
      // pictures, so the bubbles come back without being drawn again.
      try {
        await style.sources.updateGeoJsonData(
          sourceId,
          GeoJsonData.text(_encode(const [], liftPx, const {})),
        );
      } catch (e) {
        _log.fine('post bubbles not hidden: $e');
      }
      return;
    }
    final gen = ++_gen;
    final shown = [...bubbles]
      ..sort((a, b) => a.priority.compareTo(b.priority));
    if (shown.length > maxBubbles) {
      shown.removeRange(maxBubbles, shown.length);
    }
    final ids = <String, String>{};
    final newImages = <String, Uint8List>{};
    for (final b in shown) {
      final existing = _imagesByKey[b.drawKey];
      if (existing != null) {
        ids[b.postId] = existing;
        continue;
      }
      ui.Image? face;
      try {
        face = await _face(b);
        final png = await MapPostBubbleIcon.renderFull(
          name: b.isMine ? 'You' : b.authorName,
          text: b.text,
          life: b.life,
          mine: b.isMine,
          replyCount: b.replyCount,
          morePosts: b.morePosts,
          face: face,
        );
        final id = 'noa-post-${b.drawKey.hashCode.toUnsigned(32)}';
        newImages[id] = png;
        ids[b.postId] = id;
      } catch (e) {
        _log.fine('bubble ${b.postId} not drawn: $e');
      } finally {
        face?.dispose();
      }
      if (gen != _gen) {
        return;
      }
    }
    for (final mine in const [false, true]) {
      final id = _miniId(mine);
      if (!_miniOnStyle.contains(id)) {
        newImages[id] = await MapPostBubbleIcon.renderMini(mine: mine);
      }
    }
    if (gen != _gen || !identical(_style, style)) {
      return;
    }
    try {
      if (newImages.isNotEmpty) {
        await style.addImages(newImages);
        for (final id in newImages.keys) {
          if (id.startsWith('noa-post-mini-')) {
            _miniOnStyle.add(id);
          }
        }
      }
      if (gen != _gen || !identical(_style, style)) {
        return;
      }
      final keep = <String, String>{
        for (final b in shown)
          if (ids[b.postId] != null) b.drawKey: ids[b.postId]!,
      };
      await style.sources.updateGeoJsonData(
        sourceId,
        GeoJsonData.text(_encode(shown, liftPx, ids, shiftByPostId)),
      );
      // Pictures no bubble uses any more leave the style.
      for (final entry in _imagesByKey.entries) {
        if (!keep.values.contains(entry.value)) {
          try {
            await style.removeImage(entry.value);
          } catch (_) {
            // Already gone with a style reload.
          }
        }
      }
      _imagesByKey
        ..clear()
        ..addAll(keep);
    } catch (e, st) {
      _log.warning('post bubbles not updated', e, st);
    }
  }

  /// The post under a tap, or null.
  Future<String?> hitTest(MapController controller, Offset mapLocal) async {
    if (!_ready) {
      return null;
    }
    try {
      final features = await controller.queryRenderedFeatures(
        QueryGeometry.point(mapLocal),
        layerIds: hitLayerIds,
      );
      for (final f in features) {
        final id = f.properties['postId']?.toString() ?? '';
        if (id.isNotEmpty) {
          return id;
        }
      }
    } catch (e) {
      _log.fine('bubble hit test failed: $e');
    }
    return null;
  }

  static String _miniId(bool mine) => 'noa-post-mini-${mine ? 'me' : 'x'}';

  static String _encode(
    List<PostMapBubble> bubbles,
    double liftPx,
    Map<String, String> ids, [
    Map<String, (double, double)> shiftByPostId = const {},
  ]) {
    // icon-offset is in image pixels × icon-size: px × scale.
    List<double> offsetOf(String postId) {
      final (dx, lift) = shiftByPostId[postId] ?? (0.0, liftPx);
      return [dx * MapPostBubbleIcon.scale, -lift * MapPostBubbleIcon.scale];
    }

    return jsonEncode({
      'type': 'FeatureCollection',
      'features': [
        for (final b in bubbles)
          if (ids[b.postId] != null)
            {
              'type': 'Feature',
              'id': 'post-${b.postId}',
              'properties': {
                'kind': 'post',
                'postId': b.postId,
                'full': ids[b.postId],
                'mini': _miniId(b.isMine),
                'sortKey': b.priority,
                'offset': offsetOf(b.postId),
              },
              'geometry': {
                'type': 'Point',
                'coordinates': [b.lng, b.lat],
              },
            },
      ],
    });
  }

  /// The author's avatar, or their embryo when they have none yet, decoded
  /// small (null: drawn without a face).
  static Future<ui.Image?> _face(PostMapBubble b) async {
    final url = b.avatarUrl?.trim() ?? '';
    final key = b.avatarCacheKey?.trim() ?? '';
    final embryo = b.embryoAsset?.trim() ?? '';
    if ((url.isEmpty || key.isEmpty) && embryo.isEmpty) {
      return null;
    }
    try {
      final Uint8List? bytes = url.isNotEmpty && key.isNotEmpty
          ? await NoaAvatarCache.load(cacheKey: key, url: url)
          : (await rootBundle.load(embryo)).buffer.asUint8List();
      if (bytes == null || bytes.isEmpty) {
        return null;
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: MapPostBubbleConstants.faceDecodePx,
      );
      try {
        final frame = await codec.getNextFrame();
        return frame.image;
      } finally {
        codec.dispose();
      }
    } catch (e) {
      _log.fine('bubble face ${b.authorUserId} not loaded: $e');
      return null;
    }
  }
}
