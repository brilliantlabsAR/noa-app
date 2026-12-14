import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/features/world/utils/world_marker_nudge_icon.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';

/// Loads / caches PNG bytes for MapLibre [StyleController.addImage].
///
/// Network bytes come from [NoaAvatarCache] (`avatarId@version`). Style images
/// are rasterized so the longest edge is [MapNativeLayerConstants.iconDecodeMaxPx].
/// MapLibre `icon-size` is a fraction of that bitmap — leaving 32–96px embryos
/// unscaled made Global peers paint at ~6–20px while a 240px self pin looked 48px.
class WorldMarkerIconCache {
  WorldMarkerIconCache();

  static final _log = Logger('WorldMarkerIconCache');

  /// Bound concurrent PNG loads so a Global presence burst cannot spike RAM.
  static const int _maxConcurrentIconLoads = 4;

  /// Decoded PNGs by style id: loaded, but not necessarily on the map yet.
  final Map<String, Uint8List> _stylePngById = {};

  /// Ids whose image the map style really holds ([markOnStyle]). A pin may
  /// only name an image from here: one that is merely loaded draws blank,
  /// and MapLibre does not redraw it when the image arrives later.
  final Set<String> _onStyle = {};

  /// Loads in flight, so two map syncs that need the same picture share
  /// one download and decode.
  final Map<String, Future<Uint8List?>> _loading = {};

  /// Insertion-order LRU for network avatar style ids (not embryos/loader).
  final List<String> _avatarLru = [];

  /// Style ids whose PNG load failed, with the failure time. A failure is
  /// retried after [_failedRetryAfter] — a bad-network launch must not leave
  /// that pin (often the player's own) on the loader image all session.
  final Map<String, int> _failedAtMs = {};
  static const Duration _failedRetryAfter = Duration(seconds: 20);

  /// How long a failed picture is left alone before it may be tried again.
  static Duration get failedRetryAfter => _failedRetryAfter;

  /// True while some picture failed to load and has not loaded since.
  bool get hasFailedIcons => _failedAtMs.isNotEmpty;

  /// [id]'s picture failed to load a moment ago (it is retried later).
  bool failedRecently(String id) => _recentlyFailed(id);

  bool _recentlyFailed(String id) {
    final at = _failedAtMs[id];
    if (at == null) {
      return false;
    }
    final age = DateTime.now().millisecondsSinceEpoch - at;
    if (age < _failedRetryAfter.inMilliseconds) {
      return true;
    }
    _failedAtMs.remove(id);
    return false;
  }

  static bool _isProtectedStyleId(String id) {
    return id.startsWith('noa-embryo-') ||
        id == MapNativeLayerConstants.avatarLoaderImageId;
  }

  void _touchAvatarLru(String id) {
    if (_isProtectedStyleId(id)) {
      return;
    }
    _avatarLru.remove(id);
    _avatarLru.add(id);
  }

  /// Style image id for a resolved avatar (stable for addImage / icon-image).
  ///
  /// [hasNudge] appends a suffix so MapLibre swaps the sprite when session
  /// `challengeCount` appears or clears (lat/lng/avatar may be unchanged).
  static String imageIdFor({
    required String userId,
    required WorldMarkerAvatar avatar,
    bool hasNudge = false,
  }) {
    return WorldMarkerNudgeIcon.imageId(
      _baseImageIdFor(userId: userId, avatar: avatar),
      hasNudge: hasNudge,
    );
  }

  static String _baseImageIdFor({
    required String userId,
    required WorldMarkerAvatar avatar,
  }) {
    final cacheKey = avatar.cacheKey?.trim();
    final decodeTag = 'd${imagePxFor(avatar)}';
    if (cacheKey != null && cacheKey.isNotEmpty) {
      final safe = cacheKey.replaceAll(RegExp(r'[^a-zA-Z0-9@._-]'), '_');
      return 'noa-av-$safe-$decodeTag';
    }
    final url = avatar.networkUrl?.trim();
    if (url != null && url.isNotEmpty) {
      // Last resort — prefer resolving a cacheKey before this path.
      final hash = url.hashCode.toRadixString(16);
      return 'noa-av-$userId-$hash-$decodeTag';
    }
    final path = avatar.assetPath;
    if (path == null || path.isEmpty) {
      // Hatched-no-URL resolves to an empty avatar — loader tile, never embryo.
      return MapNativeLayerConstants.avatarLoaderImageId;
    }
    if (!path.contains('stage_')) {
      // Other bundled sprites (the freed shadow's "Taking shape…" pin).
      final name = path.split('/').last.replaceAll('.png', '');
      return 'noa-asset-$name-$decodeTag';
    }
    final stage = path.split('stage_').last.replaceAll('.png', '');
    return 'noa-embryo-$stage';
  }

  /// True once [imageId]'s image has been added to the map style.
  bool hasStyleBytes(String imageId) => _onStyle.contains(imageId);

  /// The style now holds these images (after a successful `addImages`).
  void markOnStyle(Iterable<String> ids) {
    for (final id in ids) {
      if (_stylePngById.containsKey(id)) {
        _onStyle.add(id);
      }
    }
  }

  Uint8List? styleBytes(String imageId) => _stylePngById[imageId];

  /// Ensures embryo stage assets 0..max are ready (call once after style load).
  Future<Map<String, Uint8List>> loadEmbryoAssets() async {
    final out = <String, Uint8List>{};
    for (var i = 0; i <= AvatarConstants.maxEmbryoStageAssetIndex; i++) {
      final id = 'noa-embryo-$i';
      if (_stylePngById.containsKey(id)) {
        out[id] = _stylePngById[id]!;
        continue;
      }
      try {
        final data = await rootBundle.load('assets/images/embryo/stage_$i.png');
        final bytes = await _downscalePng(
          data.buffer.asUint8List(),
          MapNativeLayerConstants.iconDecodeMaxPx,
        );
        _stylePngById[id] = bytes;
        out[id] = bytes;
      } catch (e, st) {
        _log.warning('embryo asset $i failed', e, st);
      }
    }
    return out;
  }

  /// Soft brand tile shown while a network portrait is still downloading.
  Future<Map<String, Uint8List>> loadAvatarLoaderAsset() async {
    const id = MapNativeLayerConstants.avatarLoaderImageId;
    if (_stylePngById.containsKey(id)) {
      return {id: _stylePngById[id]!};
    }
    try {
      final bytes = await _renderAvatarLoaderPng(
        MapNativeLayerConstants.iconDecodeMaxPx,
      );
      _stylePngById[id] = bytes;
      return {id: bytes};
    } catch (e, st) {
      _log.warning('avatar loader placeholder failed', e, st);
      return const {};
    }
  }

  /// Soft primary wash + arc (static spinner frame) for MapLibre addImage.
  static Future<Uint8List> _renderAvatarLoaderPng(int size) async {
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final rect = ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
    final bg = ui.Paint()..color = AppColors.primary.withValues(alpha: 0.12);
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(rect, ui.Radius.circular(size * 0.22)),
      bg,
    );
    final stroke = ui.Paint()
      ..color = AppColors.primary
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = (size * 0.08).clamp(2.0, 6.0)
      ..strokeCap = ui.StrokeCap.round;
    final inset = size * 0.28;
    canvas.drawArc(
      ui.Rect.fromLTWH(inset, inset, size - inset * 2, size - inset * 2),
      -1.2,
      4.2,
      false,
      stroke,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (data == null) {
      throw StateError('avatar loader png encode failed');
    }
    return data.buffer.asUint8List();
  }

  /// Returns style image id → PNG bytes for any new icons needed by [specs].
  Future<Map<String, Uint8List>> ensureIcons(
    Iterable<({String userId, WorldMarkerAvatar avatar, bool hasNudge})> specs,
  ) async {
    final needed =
        <String, ({String userId, WorldMarkerAvatar avatar, bool hasNudge})>{};
    final loaded = <String, Uint8List>{};
    for (final s in specs) {
      final id = imageIdFor(
        userId: s.userId,
        avatar: s.avatar,
        hasNudge: s.hasNudge,
      );
      final cached = _stylePngById[id];
      if (cached != null) {
        _touchAvatarLru(id);
        // Loaded by another sync that has not added it to the style yet:
        // hand it to this caller too, so its own pins never wait on that.
        if (!_onStyle.contains(id)) {
          loaded[id] = cached;
        }
        continue;
      }
      if (_recentlyFailed(id)) {
        continue;
      }
      needed[id] = (userId: s.userId, avatar: s.avatar, hasNudge: s.hasNudge);
    }
    if (needed.isEmpty) {
      return loaded;
    }

    final firstLoads = <String>{};
    final entries = needed.entries.toList(growable: false);
    var nextIndex = 0;
    Future<void> worker() async {
      while (true) {
        final i = nextIndex;
        nextIndex++;
        if (i >= entries.length) {
          return;
        }
        final e = entries[i];
        var pending = _loading[e.key];
        if (pending == null) {
          firstLoads.add(e.key);
          pending =
              _bytesForSpec(
                userId: e.value.userId,
                avatar: e.value.avatar,
                hasNudge: e.value.hasNudge,
              ).whenComplete(() {
                // A block, not `=> remove(...)`: that returns the removed
                // future (this very one), and whenComplete would then wait on
                // itself forever, so no picture ever finished loading.
                _loading.remove(e.key);
              });
          _loading[e.key] = pending;
        }
        Uint8List? bytes;
        try {
          bytes = await pending;
        } catch (e, st) {
          _log.info('[MAP_ICONS] icon load threw: ${e.runtimeType}', e, st);
          bytes = null;
        }
        if (bytes == null || bytes.isEmpty) {
          _failedAtMs[e.key] = DateTime.now().millisecondsSinceEpoch;
          continue;
        }
        _stylePngById[e.key] = bytes;
        _failedAtMs.remove(e.key);
        _touchAvatarLru(e.key);
        loaded[e.key] = bytes;
        if (!firstLoads.contains(e.key)) {
          // Shared with the sync that started this load: logged there.
          continue;
        }
        // Diagnostic (iOS drew NPCs but not players until re-login, which
        // clears the avatar disk cache): what format each icon reaches
        // MapLibre in. iOS may not draw what Android does.
        _log.info(
          '[MAP_ICONS] icon ${e.key} user=${e.value.userId} '
          '${_imageFormat(bytes)} ${bytes.length}B',
        );
      }
    }

    final workers = entries.length < _maxConcurrentIconLoads
        ? entries.length
        : _maxConcurrentIconLoads;
    await Future.wait([for (var w = 0; w < workers; w++) worker()]);
    final failed = entries.where((e) => !loaded.containsKey(e.key)).length;
    if (failed > 0) {
      _log.info(
        '[MAP_ICONS] $failed of ${entries.length} icon load(s) failed '
        '(retry after ${_failedRetryAfter.inSeconds}s)',
      );
    }
    return loaded;
  }

  Future<Uint8List?> _bytesForSpec({
    required String userId,
    required WorldMarkerAvatar avatar,
    required bool hasNudge,
  }) async {
    final baseId = imageIdFor(userId: userId, avatar: avatar);
    var base = _stylePngById[baseId];
    if (base == null || base.isEmpty) {
      base = await _loadAvatarPng(avatar);
      if (base == null || base.isEmpty) {
        return null;
      }
      _stylePngById[baseId] = base;
      // Only when it is the picture itself: under a nudge it is just an
      // ingredient and must not count against the style image cap.
      if (!hasNudge) {
        _touchAvatarLru(baseId);
      }
    }
    if (!hasNudge) {
      return base;
    }
    try {
      return await WorldMarkerNudgeIcon.composite(base);
    } catch (e, st) {
      _log.warning('nudge badge composite failed', e, st);
      return base;
    }
  }

  Future<Uint8List?> _loadAvatarPng(WorldMarkerAvatar avatar) async {
    if (avatar.useAsset) {
      try {
        final data = await rootBundle.load(avatar.assetPath!);
        return await _downscalePng(
          data.buffer.asUint8List(),
          MapNativeLayerConstants.iconDecodeMaxPx,
        );
      } catch (e, st) {
        _log.warning('asset icon failed ${avatar.assetPath}', e, st);
        return null;
      }
    }

    final url = avatar.networkUrl?.trim();
    if (url == null || url.isEmpty) {
      // Empty avatar (hatched-no-URL) maps to the loader image id — render it
      // here so the id never lands in the failed set before style preload runs.
      try {
        return await _renderAvatarLoaderPng(
          MapNativeLayerConstants.iconDecodeMaxPx,
        );
      } catch (e, st) {
        _log.warning('avatar loader render failed', e, st);
        return null;
      }
    }

    final cacheKey = avatar.cacheKey?.trim();
    if (cacheKey == null || cacheKey.isEmpty) {
      _log.info('[MAP_ICONS] avatar has a URL but no cache key: skipped');
      return null;
    }

    // The map face made on an earlier run: no download, decode or encode.
    // Only for a picture with its own version, and only while no newer
    // bytes for it are in memory: an unversioned key can be refilled with a
    // different picture, and a saved face must never hide it.
    final edge = imagePxFor(avatar);
    final mapKey = mapFaceCacheKey(cacheKey, edge);
    final saved =
        hasVersionedKey(cacheKey) &&
            NoaAvatarCache.cachedBytes(cacheKey) == null
        ? await NoaAvatarCache.readDerived(mapKey)
        : null;
    if (saved != null && isCompletePng(saved)) {
      // The original stays on disk only otherwise; a profile card opening
      // on this face reads it from memory.
      unawaited(NoaAvatarCache.warmFromDisk(cacheKey));
      return saved;
    }

    // Full-res in [NoaAvatarCache]; downscale only for MapLibre style image.
    final compressed = await NoaAvatarCache.load(cacheKey: cacheKey, url: url);
    if (compressed == null || compressed.isEmpty) {
      return null;
    }
    final face = await _downscalePng(compressed, edge);
    // Unchanged means already the right size, or not decodable: nothing new
    // to keep beyond the original.
    if (!identical(face, compressed) && hasVersionedKey(cacheKey)) {
      unawaited(NoaAvatarCache.saveDerived(mapKey, face));
    }
    return face;
  }

  /// True for `avatarId@<version>` keys (a crowd face's
  /// `avatarId#g@<version>` too): a new picture always comes with a new
  /// version, so a face saved for one never goes stale. Fallback keys
  /// (`user:…`, `npc:…`, `thumb:…`) can hold a different picture later.
  /// Longest edge of [avatar]'s style image: a Global crowd face's
  /// downloaded picture is kept at
  /// [MapNativeLayerConstants.crowdFaceImagePx], everything else at
  /// [MapNativeLayerConstants.iconDecodeMaxPx].
  static int imagePxFor(WorldMarkerAvatar avatar) {
    final key = avatar.cacheKey?.trim() ?? '';
    final url = avatar.networkUrl?.trim() ?? '';
    if (!avatar.useAsset &&
        url.isNotEmpty &&
        key.contains(MapNativeLayerConstants.globalFaceKeySuffix)) {
      return MapNativeLayerConstants.crowdFaceImagePx;
    }
    return MapNativeLayerConstants.iconDecodeMaxPx;
  }

  static bool hasVersionedKey(String cacheKey) {
    if (cacheKey.startsWith('user:') ||
        cacheKey.startsWith('npc:') ||
        cacheKey.startsWith('thumb:')) {
      return false;
    }
    return _versionedKey.hasMatch(cacheKey);
  }

  static final RegExp _versionedKey = RegExp(r'^[^@]+@\d+$');

  /// Disk key of the map face made from the picture saved under [cacheKey].
  /// Carries the size, so a different size never reads an old file.
  static String mapFaceCacheKey(
    String cacheKey, [
    int edge = MapNativeLayerConstants.iconDecodeMaxPx,
  ]) => '$cacheKey#map$edge';

  /// A PNG that was written to the end (signature and closing IEND chunk), so
  /// a file cut short by a crash is made again rather than drawn blank.
  static bool isCompletePng(Uint8List b) {
    if (b.length < 20) {
      return false;
    }
    const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (var i = 0; i < signature.length; i++) {
      if (b[i] != signature[i]) {
        return false;
      }
    }
    // ... 0000 'IEND' <4-byte CRC>
    final end = b.length - 8;
    return b[end] == 0x49 &&
        b[end + 1] == 0x45 &&
        b[end + 2] == 0x4E &&
        b[end + 3] == 0x44;
  }

  /// Rasterize so the longest edge is exactly [maxEdge] (upscale or downscale).
  ///
  /// Required for MapLibre: `icon-size` = logicalPx / [maxEdge]. Small source
  /// PNGs (embryos, 64px portraits) must not stay small or Global peers look
  /// tiny next to a 240px self sprite.
  static Future<Uint8List> _downscalePng(Uint8List input, int maxEdge) async {
    if (maxEdge <= 0 || input.isEmpty) {
      return input;
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      // The size comes from the file header: no full decode just to read it.
      buffer = await ui.ImmutableBuffer.fromUint8List(input);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final srcW = descriptor.width;
      final srcH = descriptor.height;

      final longest = srcW > srcH ? srcW : srcH;
      if (longest == maxEdge && srcW <= maxEdge && srcH <= maxEdge) {
        return input;
      }

      final scale = maxEdge / longest;
      final targetW = (srcW * scale).round().clamp(1, maxEdge);
      final targetH = (srcH * scale).round().clamp(1, maxEdge);

      codec = await descriptor.instantiateCodec(
        targetWidth: targetW,
        targetHeight: targetH,
      );
      final frame = await codec.getNextFrame();
      image = frame.image;
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        return input;
      }
      return byteData.buffer.asUint8List();
    } catch (_) {
      return input;
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  static String _imageFormat(Uint8List b) {
    if (b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E) {
      return 'png';
    }
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'jpeg';
    }
    if (b.length >= 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[8] == 0x57 &&
        b[9] == 0x45) {
      return 'webp';
    }
    return 'unknown';
  }

  /// A (re)loaded MapLibre style holds no images. Forget every id we think is
  /// on the style so [ensureIcons] / embryo + loader loads add them again.
  /// Failed ids are kept so broken URLs are not retried in a loop.
  void forgetStyleImages() {
    _stylePngById.clear();
    _onStyle.clear();
    _avatarLru.clear();
  }

  /// Forget specific ids that never reached the style (stale sync, add
  /// failure) so the next [ensureIcons] loads and adds them again.
  ///
  /// [keepOnStyle]: leave alone the ids the style does hold (another sync
  /// added the same shared picture before this one failed).
  void forgetStyleIds(Iterable<String> ids, {bool keepOnStyle = false}) {
    for (final id in ids) {
      if (keepOnStyle && _onStyle.contains(id)) {
        continue;
      }
      _stylePngById.remove(id);
      _onStyle.remove(id);
      _avatarLru.remove(id);
    }
  }

  /// Drop least-recent avatar style bytes not in [keepIds].
  ///
  /// Returns image ids that should also be removed from the MapLibre style.
  /// Embryos / loader are never pruned.
  List<String> pruneUnusedAvatarImages(Set<String> keepIds) {
    final evicted = <String>[];
    // Only over the cap, least-recent first. Unused icons stay on the style:
    // an overlay / MiniApp empties the map for a moment, and dropping every
    // icon then made every pin reload (spinner) when the map came back.
    var i = 0;
    while (_avatarLru.length - evicted.length >
            MapNativeLayerConstants.maxStyleAvatarImages &&
        i < _avatarLru.length) {
      final id = _avatarLru[i];
      i++;
      // Not on the style yet = another sync is adding it right now:
      // evicting it would leave it on the style with nobody tracking it.
      if (keepIds.contains(id) ||
          _isProtectedStyleId(id) ||
          !_onStyle.contains(id)) {
        continue;
      }
      evicted.add(id);
    }
    for (final id in evicted) {
      _avatarLru.remove(id);
      _stylePngById.remove(id);
      _onStyle.remove(id);
    }
    return evicted;
  }

  /// Debug helper — feature count in a GeoJSON FeatureCollection string.
  static int featureCount(String geoJson) {
    try {
      final map = jsonDecode(geoJson) as Map<String, dynamic>;
      final features = map['features'];
      if (features is List) {
        return features.length;
      }
    } catch (_) {}
    return 0;
  }
}
