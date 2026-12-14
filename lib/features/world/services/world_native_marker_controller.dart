import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:logging/logging.dart';
import 'package:maplibre/maplibre.dart';
import 'package:noa/core/constants/map_style_constants.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/services/map_ambient_cache_service.dart';
import 'package:noa/features/world/services/map_country_grid.dart';
import 'package:noa/features/world/services/world_marker_icon_cache.dart';
import 'package:noa/features/world/utils/local_peer_slots.dart';
import 'package:noa/features/world/utils/local_stack_fan.dart';
import 'package:noa/features/world/utils/map_coincident_groups.dart';
import 'package:noa/features/world/utils/map_crowd_layout.dart';
import 'package:noa/features/world/utils/map_marker_badge.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';
import 'package:noa/models/friend_search_user.dart';

part 'world_native_marker_crowd.dart';

/// MapLibre GeoJSON + SymbolLayer pins (solos + clusters).
class WorldNativeMarkerController {
  WorldNativeMarkerController({WorldMarkerIconCache? iconCache})
    : _icons = iconCache ?? WorldMarkerIconCache();

  static final _log = Logger('WorldNativeMarkerController');

  final WorldMarkerIconCache _icons;
  StyleController? _style;
  bool _layersReady = false;
  bool _disposed = false;
  int _syncGen = 0;
  String? _lastSyncKey;

  /// Peer fingerprint (friends/clusters/level) — excludes viewer GPS bucket.
  String? _lastPeerKey;

  /// Peer fingerprint of the sync currently running (pre-await).
  String? _inFlightPeerKey;

  /// What each of our sources last got, by source id: the same data is not
  /// sent again (every update restarts MapLibre's symbol fade, which reads
  /// as flicker). Cleared with the style.
  final Map<String, String> _sourceData = {};

  /// Sends [data] to source [id] unless it already holds exactly that.
  Future<void> _setSource(
    StyleController style, {
    required String id,
    required String data,
  }) async {
    if (identical(_style, style) && _sourceData[id] == data) {
      return;
    }
    // Sends reach the map in order, so what was last sent is what it will
    // hold: noted before the await, or an overlapping sync wanting the
    // older data back would skip while this send is still on its way. A
    // style swap clears these.
    if (identical(_style, style)) {
      _sourceData[id] = data;
    }
    try {
      await style.sources.updateGeoJsonData(id, GeoJsonData.text(data));
    } catch (_) {
      if (identical(_style, style) && _sourceData[id] == data) {
        _sourceData.remove(id);
      }
      rethrow;
    }
  }

  /// Icons being added to a style right now, by id. Overlapping syncs (a
  /// fly out to Global starts several) wait on these instead of adding the
  /// same picture again: each add decodes it on the platform thread.
  final Map<String, ({StyleController style, Future<void> done})> _iconAdds =
      {};
  MapZoomLevel? _lastSyncLevel;

  /// Signed-in user of the last sync. Never hold one account's markers for
  /// another (logout → new login).
  String? _lastSyncSelfId;

  /// Last `[MAP_MARKERS]` trace line (dedupe identical repeats).
  String? _lastTrace;

  /// Latest viewer while a peer-identical sync is already in flight.
  double? _pendingViewerLat;
  double? _pendingViewerLng;
  double? _pendingBearingDeg;

  /// Last solo specs (selection chrome / hit resolve).
  List<WorldNativeSymbolSpec> lastSoloSpecs = const [];
  List<WorldNativeSymbolSpec> lastClusterSpecs = const [];

  /// "+N" circles beside piles that hold more people than they draw. Kept
  /// apart from [lastClusterSpecs]: they are not people (no avatar to load,
  /// no user to select).
  List<WorldNativeSymbolSpec> lastMoreSpecs = const [];

  /// "+N" style images already on the current style.
  final Set<String> _moreImagesOnStyle = {};

  /// Set by the page: run another sync. Called when pictures that failed to
  /// load may be tried again, so they do not stay loading tiles until the
  /// player happens to move the map.
  VoidCallback? onRetryWanted;

  /// Called whenever new pins have been sent to the map (faces moved,
  /// appeared or got their picture): post bubbles over faces follow them at
  /// once instead of after every picture has loaded.
  VoidCallback? onFacesPublished;
  Timer? _iconRetryTimer;

  /// Retries in a row without a single new picture; a picture the server
  /// keeps refusing must not make the map sync forever.
  static const int _maxIconRetries = 3;
  int _iconRetriesLeft = _maxIconRetries;

  void _planIconRetry({required bool loadedAny}) {
    if (loadedAny) {
      _iconRetriesLeft = _maxIconRetries;
    }
    if (!_icons.hasFailedIcons ||
        _iconRetriesLeft <= 0 ||
        _iconRetryTimer != null ||
        _disposed) {
      return;
    }
    _iconRetryTimer = Timer(
      WorldMarkerIconCache.failedRetryAfter + const Duration(seconds: 1),
      () {
        _iconRetryTimer = null;
        if (_disposed) {
          return;
        }
        _iconRetriesLeft--;
        _log.info(
          '[MAP_ICONS] retrying failed icon(s), $_iconRetriesLeft more after',
        );
        // The same pins again: without this the sync sees nothing new.
        _lastSyncKey = null;
        _lastPeerKey = null;
        onRetryWanted?.call();
      },
    );
  }

  /// The zoom the sync key carries. The Global crowd is laid out per half
  /// step ([MapCrowdLayout.layoutZoom]) and nothing else on Global follows
  /// the zoom, so a pinch republishes the faces only when that step changes.
  static double? _keyZoom(MapZoomLevel level, double? zoom) {
    if (zoom == null || level != MapZoomLevel.global) {
      return zoom;
    }
    return MapCrowdLayout.layoutZoom(zoom);
  }

  /// Something is on the map from the last sync: a Global crowd may have
  /// no pin at all (no location for you), only faces.
  bool get _paintedAny =>
      lastSoloSpecs.isNotEmpty || lastClusterSpecs.isNotEmpty;

  /// The piles behind [lastClusterSpecs] after the Global fold (a solo or
  /// "me" that joined a backend pile is in here, not in the presence
  /// clusters) — what a tap must hit-test against.
  List<MapPresenceCluster> lastPaintedClusters = const [];

  /// The last Global crowd: where each face stood, and each block's layout
  /// to reuse while its people stay the same.
  MapCrowdPlacement? _lastCrowd;

  /// Global crowd faces in the last publish (kept through a picture retry).
  Set<String> _crowdDrawnIds = const {};

  /// While Global is drawn as a crowd: the ids still drawn as pins at their
  /// own spot (you, a searched player). Everyone else in
  /// [lastPaintedFriends] is drawn as a crowd face somewhere else, so a tap
  /// test on real positions must skip them. Null when not a crowd.
  Set<String>? get crowdPinnedIds => _crowdPinnedIds;
  Set<String>? _crowdPinnedIds;

  /// As drawn: on Local, people near you stand in [LocalPeerSlots] places
  /// round you. Hit tests use these; cards use [realPosition].
  List<FriendLocation> lastPaintedFriends = const [];

  final LocalPeerSlots _localSlots = LocalPeerSlots();

  /// Local rows before [_localSlots] moved anyone (the walk / turn repaint
  /// places them again from these).
  List<FriendLocation> _localUnplaced = const [];
  double? _localZoom;
  Set<String> _localKeepIds = const {};

  /// Who stood in a place and how many hid behind "+N" in the last full
  /// paint: a walk / turn repaint that changes either needs a full sync
  /// (pins to add or drop, the "+N" to redraw).
  Set<String> _paintedSlotted = const {};
  int _paintedHidden = 0;

  List<FriendLocation> _placeLocal({
    required List<FriendLocation> friends,
    required String selfUserId,
    required double? viewerLat,
    required double? viewerLng,
  }) {
    return _localSlots.place(
      friends: friends,
      selfUserId: selfUserId,
      viewerLat: viewerLat,
      viewerLng: viewerLng,
      zoom: _localZoom,
      keepIds: _localKeepIds,
      // The circle is a ring on the ground (the tilt draws it as an oval):
      // who is in it and where each stands never change as the map turns,
      // only who overlaps whom. Measured on screen instead, turning moved
      // people at the edge in and out of it and repainted every pin.
      cameraBearingDeg: null,
      pitchDeg: 0,
    );
  }

  /// [painted] at its real GPS point: what a card, distance or "See on map"
  /// must use for someone drawn in a place round you.
  FriendLocation realPosition(FriendLocation painted) =>
      _localSlots.realOf(painted);

  /// Everyone inside the Local circle, for the list its "+N" opens; null
  /// when that "+N" is not drawn.
  MapPresenceCluster? get localPile => _localSlots.pile;

  /// Someone inside the Local circle (drawn or behind "+N"), real row.
  FriendLocation? localNear(String userId) =>
      _localSlots.near.where((f) => f.userId == userId).firstOrNull;

  Future<void> attachStyle(StyleController style) async {
    if (_disposed) {
      return;
    }
    _style = style;
    _layersReady = false;
    // A (re)loaded style has empty sources and none of our avatar images.
    // Forget what the previous style held: otherwise the next sync sees an
    // identical key and returns early, pins never come back, and the self
    // pin still counts as painted so the hero avatar stays hidden.
    _syncGen++;
    _log.info('[MAP_ICONS] style attached — forgetting cached style icons');
    _icons.forgetStyleImages();
    lastSoloSpecs = const [];
    lastClusterSpecs = const [];
    lastMoreSpecs = const [];
    _moreImagesOnStyle.clear();
    _sourceData.clear();
    lastPaintedClusters = const [];
    _lastCrowd = null;
    _crowdDrawnIds = const {};
    _crowdPinnedIds = null;
    _lastSyncKey = null;
    _lastPeerKey = null;
    _inFlightPeerKey = null;
    await _ensureLayers();
    // A newer style can land while this one is still being filled (style
    // reload, hot restart, map torn down). MapLibre refuses addImage on the
    // old one; the newer style's own attachStyle adds the images instead.
    try {
      final embryos = await _icons.loadEmbryoAssets();
      if (embryos.isNotEmpty && _style == style) {
        await style.addImages(embryos);
        if (identical(_style, style)) {
          _icons.markOnStyle(embryos.keys);
        }
      }
      final loader = await _icons.loadAvatarLoaderAsset();
      if (loader.isNotEmpty && _style == style) {
        await style.addImages(loader);
        if (identical(_style, style)) {
          _icons.markOnStyle(loader.keys);
        }
      }
    } catch (e) {
      _log.info('[MAP_ICONS] style replaced while adding base images: $e');
    }
    await MapAmbientCacheService.applyCap();
  }

  static const Map<String, Object> _symbolLayout = {
    'icon-image': ['get', 'icon'],
    'icon-size': ['get', 'size'],
    'icon-anchor': 'bottom',
    'icon-allow-overlap': true,
    'icon-ignore-placement': true,
    'icon-offset': ['get', 'iconOffset'],
    'symbol-sort-key': ['get', 'sortKey'],
    // Selected pin name via SymbolLayer text.
    'text-field': [
      'case',
      [
        '==',
        ['get', 'selected'],
        1,
      ],
      ['get', 'name'],
      '',
    ],
    'text-size': 11,
    'text-font': MapStyleConstants.labelFont,
    'text-anchor': 'top',
    // Under the face, which may be lined up sideways out of a pile.
    'text-offset': ['get', 'textOffset'],
    'text-optional': true,
    'text-allow-overlap': true,
  };

  /// A soft oval under each pin's feet, lying on the map: the map's tilt
  /// squashes it and turning the map turns it, so the sprites stand on the
  /// ground instead of floating. Sized from the pin's icon size (the drawn
  /// width is size × [MapNativeLayerConstants.iconLayoutReferencePx]).
  /// Pins pushed sideways out of a pile have none: the shadow cannot follow
  /// a screen offset.
  static const Map<String, Object> _shadowPaint = {
    'circle-pitch-alignment': 'map',
    'circle-radius': [
      '*',
      ['get', 'size'],
      62,
    ],
    'circle-color': '#0A1A3A',
    'circle-opacity': 0.22,
    'circle-blur': 0.7,
  };

  static const List<Object> _shadowFilter = [
    '==',
    ['get', 'offsetX'],
    0,
  ];

  /// Local only: Global avatars are tiny and the map is flat.
  static const double _shadowMinZoom = 12;

  static const Map<String, Object> _symbolPaint = {
    'text-color': '#1A1A1A',
    'text-halo-color': '#FFFFFF',
    'text-halo-width': 1.2,
  };

  static StyleLayer _symbolLayer({
    required String id,
    required String sourceId,
  }) => StyleLayer.fromJson({
    'id': id,
    'type': 'symbol',
    'source': sourceId,
    'layout': _symbolLayout,
    'paint': _symbolPaint,
  });

  Future<void> _ensureLayers() async {
    final style = _style;
    if (style == null || _layersReady) {
      return;
    }
    try {
      // Self gets its own source + layer on top (filters on one source did
      // not keep NPCs under the avatar on iOS).
      for (final id in const [
        MapNativeLayerConstants.soloSourceId,
        MapNativeLayerConstants.soloSelfSourceId,
      ]) {
        await style.sources.add(
          GeoJsonSource.data(
            id: id,
            data: GeoJsonData.text(WorldNativeGeoJson.emptyCollection()),
          ),
        );
      }
      await style.sources.add(
        GeoJsonSource.data(
          id: MapNativeLayerConstants.clusterSourceId,
          data: GeoJsonData.text(WorldNativeGeoJson.emptyCollection()),
        ),
      );
      // Ground shadows first, under every pin.
      for (final (id, sourceId) in const [
        (
          MapNativeLayerConstants.soloShadowLayerId,
          MapNativeLayerConstants.soloSourceId,
        ),
        (
          MapNativeLayerConstants.soloSelfShadowLayerId,
          MapNativeLayerConstants.soloSelfSourceId,
        ),
      ]) {
        // Decoration only: a style that refuses it must not stop the pins
        // being added below.
        try {
          await style.layers.add(
            StyleLayer.fromJson({
              'id': id,
              'type': 'circle',
              'source': sourceId,
              'minzoom': _shadowMinZoom,
              'filter': _shadowFilter,
              'paint': _shadowPaint,
            }),
          );
        } catch (e, st) {
          _log.warning('ground shadow layer $id not added', e, st);
        }
      }
      // Added bottom → top: every other pin, then self.
      for (final (id, sourceId) in const [
        (
          MapNativeLayerConstants.soloLayerId,
          MapNativeLayerConstants.soloSourceId,
        ),
        (
          MapNativeLayerConstants.soloSelfLayerId,
          MapNativeLayerConstants.soloSelfSourceId,
        ),
      ]) {
        await style.layers.add(_symbolLayer(id: id, sourceId: sourceId));
      }
      await style.layers.add(
        _symbolLayer(
          id: MapNativeLayerConstants.clusterLayerId,
          sourceId: MapNativeLayerConstants.clusterSourceId,
        ),
      );
      _layersReady = true;
      _log.info('Native solo/cluster symbol layers ready');
    } catch (e, st) {
      _log.warning('ensureLayers (may already exist)', e, st);
      _layersReady = true;
    }
  }

  /// Clear symbols on MiniApp settle (keep map alive).
  Future<void> clearMarkers() async {
    _lastSyncKey = null;
    _lastPeerKey = null;
    _inFlightPeerKey = null;
    _pendingViewerLat = null;
    _pendingViewerLng = null;
    _pendingBearingDeg = null;
    await sync(
      friends: const [],
      clusters: const [],
      level: MapZoomLevel.global,
      selfUserId: '',
      selectedId: null,
      pinSelfOnMap: false,
      allowEmpty: true,
    );
  }

  /// Drop native self pin (Home/Local PersistentAvatar owns me).
  Future<void> stripSelfPin(String selfUserId) async {
    if (_disposed) {
      return;
    }
    final style = _style;
    final sid = selfUserId.trim();
    if (style == null || sid.isEmpty) {
      return;
    }
    final nextSolos = [
      for (final s in lastSoloSpecs)
        if (s.userId != sid) s,
    ];
    final nextFriends = [
      for (final f in lastPaintedFriends)
        if (f.userId != sid) f,
    ];
    if (nextSolos.length == lastSoloSpecs.length) {
      return;
    }
    lastSoloSpecs = nextSolos;
    lastPaintedFriends = nextFriends;
    _lastSyncKey = null;
    try {
      await _publishSolos(style, nextSolos);
    } catch (e, st) {
      _log.warning('stripSelfPin failed', e, st);
    }
  }

  /// Viewer / bearing-only change: rebuild Local sizes for the already
  /// painted set and republish the GeoJSON, keeping each pin's current
  /// (loaded or placeholder) image id. Global sizes ignore the viewer.
  Future<void> _republishPerspective({
    required StyleController style,
    required MapZoomLevel level,
    required String selfUserId,
    required String? selectedId,
    required double? viewerLat,
    required double? viewerLng,
    required double? cameraBearingDeg,
    required String syncKey,
  }) async {
    if (level != MapZoomLevel.local) {
      _lastSyncKey = syncKey;
      return;
    }
    // Same rows and centre: the cached places. The circle follows the
    // viewer when your own avatar is not drawn (before the hatch, a game),
    // and its places stretch as the tilted map turns.
    final placed = _placeLocal(
      friends: _localUnplaced,
      selfUserId: selfUserId,
      viewerLat: viewerLat,
      viewerLng: viewerLng,
    );
    // Someone in or out of a place, or the "+N" count changed: there are
    // pins to add or drop and a "+N" to redraw, which this path cannot do.
    final slotted = _localSlots.slotted;
    if (_localSlots.hidden != _paintedHidden ||
        slotted.length != _paintedSlotted.length ||
        !slotted.containsAll(_paintedSlotted)) {
      _lastSyncKey = null;
      _lastPeerKey = null;
      onRetryWanted?.call();
      return;
    }
    final placedById = {for (final f in placed) f.userId: f};
    lastPaintedFriends = [
      for (final f in lastPaintedFriends) placedById[f.userId] ?? f,
    ];
    final fresh = WorldNativeGeoJson.buildSoloSpecs(
      friends: lastPaintedFriends,
      level: level,
      selfUserId: selfUserId,
      selectedId: selectedId,
      viewerLat: viewerLat,
      viewerLng: viewerLng,
      cameraBearingDeg: cameraBearingDeg,
      slottedIds: _localSlots.slotted,
    );
    final sizeByUserId = {for (final s in fresh) s.userId: s.iconSize};
    // Turning changes which pin is nearest the bottom, so overlap order too.
    final sortKeyByUserId = {for (final s in fresh) s.userId: s.sortKey};
    final depthByUserId = {for (final s in fresh) s.userId: s.depthLayer};
    // A pile's line-up is on screen: turning the map re-orders it.
    final sid = selfUserId.trim();
    final fan = LocalStackFan.offsets(
      friends: lastPaintedFriends,
      zoom: _localZoom,
      skipIds: {?sid.isEmpty ? null : sid},
      fixedIds: _localSlots.slotted,
      cameraBearingDeg: cameraBearingDeg ?? 0,
      pitchDeg: MapViewportConstants.localPitch,
    );
    final resized = [
      for (final s in lastSoloSpecs)
        WorldNativeSymbolSpec(
          featureId: s.featureId,
          userId: s.userId,
          latitude: placedById[s.userId]?.latitude ?? s.latitude,
          longitude: placedById[s.userId]?.longitude ?? s.longitude,
          imageId: s.imageId,
          iconSize: sizeByUserId[s.userId] ?? s.iconSize,
          offsetX: fan[s.userId] ?? 0,
          offsetY: s.offsetY,
          kind: s.kind,
          name: s.name,
          selected: s.selected,
          avatar: s.avatar,
          sortKey: sortKeyByUserId[s.userId] ?? s.sortKey,
          cellId: s.cellId,
          hasNudge: s.hasNudge,
          depthLayer: depthByUserId[s.userId] ?? s.depthLayer,
        ),
    ];
    lastSoloSpecs = resized;
    _lastSyncKey = syncKey;
    // The "+N" stands on screen right of the circle: turning the map (or
    // the circle following you) moves where that is.
    final more = WorldNativeGeoJson.buildLocalMoreSpec(
      center: _localSlots.center,
      hidden: _localSlots.hidden,
      zoom: _localZoom,
      cameraBearingDeg: cameraBearingDeg ?? 0,
    );
    final nextMore = [
      for (final m in lastMoreSpecs)
        if (m.cellId != LocalPeerSlots.pileCellId) m,
      ?more,
    ];
    try {
      await _publishSolos(style, resized);
      if (more != null) {
        lastMoreSpecs = nextMore;
        await _setSource(
          style,
          id: MapNativeLayerConstants.clusterSourceId,
          data: WorldNativeGeoJson.encode([...lastClusterSpecs, ...nextMore]),
        );
      }
    } catch (e, st) {
      _log.warning('updateGeoJsonSource (perspective) failed', e, st);
    }
  }

  /// Fingerprint of sync inputs. Omit viewer to get the peer-only key used to
  /// avoid cancelling in-flight icon loads on GPS / compass-adjacent rebuilds.
  String _syncInputKey({
    required List<FriendLocation> friends,
    required List<MapPresenceCluster> clusters,
    required MapZoomLevel level,
    required String selfUserId,
    required String? selectedId,
    String? selectedHint,
    FriendLocation? searchPin,
    FriendSearchUser? clusterInjectUser,
    String? clusterInjectCellId,
    required bool pinSelfOnMap,
    double? viewerLat,
    double? viewerLng,
    double? cameraZoom,
    double? cameraBearingDeg,
    Set<String> nudgeUserIds = const {},
    Set<String> reachNpcIds = const {},
    Set<String> posterIds = const {},
  }) {
    return [
      level.name,
      cameraZoom?.toStringAsFixed(1) ?? '',
      (nudgeUserIds.toList()..sort()).join(','),
      // A new or ended post re-orders the faces of Global piles.
      'post:${(posterIds.toList()..sort()).join(',')}',
      // NPCs within reach carry the `!`; in the peer key as well, so crossing
      // the boundary reloads the sprite (the perspective path keeps icons).
      'reach:${(reachNpcIds.toList()..sort()).join(',')}',
      selfUserId,
      'flyPin:${pinSelfOnMap ? 1 : 0}',
      selectedId ?? '',
      selectedHint ?? '',
      searchPin?.userId ?? '',
      clusterInjectUser?.userId ?? '',
      clusterInjectCellId ?? '',
      // Viewer bucket (~12 m) so Local depth sizes refresh while walking.
      if (viewerLat != null && viewerLng != null)
        '${(viewerLat * MapMotionConstants.perspectiveViewerBucketsPerDeg).round()}:'
            '${(viewerLng * MapMotionConstants.perspectiveViewerBucketsPerDeg).round()}',
      // Coarse bearing bucket so peer sizes republish when the user turns.
      if (cameraBearingDeg != null) 'brg:${_bearingBucket(cameraBearingDeg)}',
      friends.length,
      clusters.length,
      for (final f in friends) friendSyncFingerprint(f),
      for (final c in clusters)
        '${c.cellId}:${c.count}:'
            // Faces without their own point stand round the pile's centre.
            '${c.latitude.toStringAsFixed(4)}:${c.longitude.toStringAsFixed(4)}:'
            '${[for (final u in c.representatives) clusterUserSyncFingerprint(u)].join(',')}',
    ].join('|');
  }

  /// Per-pin part of the sync key. Carries every [mapMarkerHasNudge] input so
  /// accepting a friend request (or a challenge clearing) repaints the `!`.
  @visibleForTesting
  static String friendSyncFingerprint(FriendLocation f) =>
      '${f.userId}:${f.latitude}:${f.longitude}:${f.avatar}:'
      '${f.challengeCount}:${f.relationship.name}:${f.pendingChallengeId ?? ''}';

  /// Per-avatar part of a cluster's sync key (same nudge inputs as solos).
  @visibleForTesting
  static String clusterUserSyncFingerprint(FriendSearchUser u) =>
      '${u.userId}:${u.challengeCount}:${u.relationship.name}:'
      // A crowd face stands at the person's own point.
      '${u.latitude?.toStringAsFixed(4)}:${u.longitude?.toStringAsFixed(4)}';

  static int _bearingBucket(double bearingDeg) {
    const step = MapMotionConstants.perspectiveBearingBucketDeg;
    final buckets = (360 / step).round();
    return ((bearingDeg % 360) / step).round() % buckets;
  }

  /// Diagnostic: one info line per distinct sync outcome.
  /// Debug builds only; [line] is built lazily so release pays nothing.
  void _trace(String Function() build) {
    if (!kDebugMode) {
      return;
    }
    final line = build();
    if (line == _lastTrace) {
      return;
    }
    _lastTrace = line;
    _log.info('[MAP_MARKERS] $line');
  }

  /// True when a newer [sync] superseded this generation.
  bool _isStaleSync(int gen) => _disposed || gen != _syncGen;

  /// Adds icons that [WorldMarkerIconCache.ensureIcons] just loaded.
  ///
  /// The cache marks ids as on-style before this runs, so the add must happen
  /// even for a stale sync — otherwise cache and style disagree for good and
  /// that pin paints blank. Ids that never reach the style (style swapped,
  /// add failed) are forgotten so the next sync reloads them.
  /// Ids already on [style] are skipped, and ids another sync is adding to
  /// it are waited for, so each picture is added once.
  Future<bool> _commitLoadedIcons(
    StyleController style,
    Map<String, Uint8List> images,
    String label,
  ) async {
    if (images.isEmpty) {
      return true;
    }
    if (_disposed || !identical(_style, style)) {
      _log.info(
        '[MAP_ICONS] $label: ${images.length} icon(s) dropped (style changed)',
      );
      _icons.forgetStyleIds(images.keys);
      return false;
    }
    final fresh = <String, Uint8List>{};
    final others = <Future<void>>{};
    for (final e in images.entries) {
      if (_icons.hasStyleBytes(e.key)) {
        continue;
      }
      final adding = _iconAdds[e.key];
      if (adding != null && identical(adding.style, style)) {
        others.add(adding.done);
        continue;
      }
      fresh[e.key] = e.value;
    }
    if (fresh.isEmpty) {
      await Future.wait(others);
      return true;
    }
    final add = style.addImages(fresh);
    // Waiters only need to know it ended; this caller handles a failure.
    final done = add.then<void>((_) {}, onError: (Object _) {});
    for (final id in fresh.keys) {
      _iconAdds[id] = (style: style, done: done);
    }
    try {
      await add;
      // Only now may a pin name these images, and only if this is still
      // the style that got them.
      if (identical(_style, style)) {
        _icons.markOnStyle(fresh.keys);
      }
      _log.info('[MAP_ICONS] $label: added ${fresh.length} icon(s)');
      await Future.wait(others);
      return true;
    } catch (e, st) {
      _icons.forgetStyleIds(fresh.keys, keepOnStyle: true);
      _log.warning('addImages ($label) failed', e, st);
      return false;
    } finally {
      for (final id in fresh.keys) {
        if (identical(_iconAdds[id]?.done, done)) {
          _iconAdds.remove(id);
        }
      }
    }
  }

  /// Clear in-flight peer lock only if [gen] still owns it.
  void _releaseInFlightIfOwner(int gen) {
    if (gen == _syncGen) {
      _inFlightPeerKey = null;
    }
  }

  Future<void> sync({
    required List<FriendLocation> friends,
    required List<MapPresenceCluster> clusters,
    required MapZoomLevel level,
    required String selfUserId,
    required String? selectedId,
    String? selectedHint,
    FriendLocation? searchPin,
    FriendSearchUser? clusterInjectUser,
    String? clusterInjectCellId,
    bool pinSelfOnMap = false,
    bool allowEmpty = false,
    bool hideSelf = false,
    void Function()? onSelfPublished,
    double? viewerLat,
    double? viewerLng,
    double? cameraZoom,
    double? cameraBearingDeg,
    Set<String> nudgeUserIds = const {},

    /// The player's own NPCs: never a `!`, an encounter with them is refused.
    Set<String> ownNpcIds = const {},

    /// Who has a live post on the map: their faces lead Global piles.
    Set<String> posterIds = const {},

    /// Reads the drawn water for Global crowd faces zoomed in
    /// ([WorldNativeMarkerCrowd.drawnWater]); called only when the crowd is
    /// laid out.
    Future<WaterAt?> Function()? waterAt,
  }) async {
    if (_disposed) {
      return;
    }
    final style = _style;
    if (style == null) {
      _trace(
        () => 'skip: no style (level=${level.name} friends=${friends.length})',
      );
      return;
    }

    final reachNpcIds = level == MapZoomLevel.local
        ? npcIdsInReach(
            friends,
            viewerLat: viewerLat,
            viewerLng: viewerLng,
            ownNpcIds: ownNpcIds,
          )
        : const <String>{};
    final peerKey = _syncInputKey(
      friends: friends,
      clusters: clusters,
      level: level,
      selfUserId: selfUserId,
      selectedId: selectedId,
      selectedHint: selectedHint,
      searchPin: searchPin,
      clusterInjectUser: clusterInjectUser,
      clusterInjectCellId: clusterInjectCellId,
      pinSelfOnMap: pinSelfOnMap,
      viewerLat: null,
      viewerLng: null,
      cameraZoom: _keyZoom(level, cameraZoom),
      cameraBearingDeg: null,
      nudgeUserIds: nudgeUserIds,
      reachNpcIds: reachNpcIds,
      posterIds: posterIds,
    );
    final inputKey = _syncInputKey(
      friends: friends,
      clusters: clusters,
      level: level,
      selfUserId: selfUserId,
      selectedId: selectedId,
      selectedHint: selectedHint,
      searchPin: searchPin,
      clusterInjectUser: clusterInjectUser,
      clusterInjectCellId: clusterInjectCellId,
      pinSelfOnMap: pinSelfOnMap,
      viewerLat: viewerLat,
      viewerLng: viewerLng,
      cameraZoom: _keyZoom(level, cameraZoom),
      cameraBearingDeg: cameraBearingDeg,
      nudgeUserIds: nudgeUserIds,
      reachNpcIds: reachNpcIds,
      posterIds: posterIds,
    );
    if (inputKey == _lastSyncKey && _paintedAny) {
      return;
    }
    _trace(
      () =>
          'sync level=${level.name} friends=${friends.length} '
          'npc=${friends.where((f) => f.isNpc).length} '
          'self=${friends.any((f) => f.userId == selfUserId)} '
          'clusters=${clusters.length} inFlight=${peerKey == _inFlightPeerKey} '
          'layers=$_layersReady',
    );
    // Same friends/clusters already loading — GPS wobble + compass camera
    // rebuilds must NOT bump [_syncGen] (that cancelled NPC icon downloads
    // and left only self / one nearby pin until Global→Local).
    if (peerKey == _inFlightPeerKey) {
      _pendingViewerLat = viewerLat;
      _pendingViewerLng = viewerLng;
      _pendingBearingDeg = cameraBearingDeg;
      return;
    }
    // A different sync still loading (a quick Local → Global → Local, say) is
    // out of date: a full sync must replace it. A perspective republish does
    // not cancel it, so it would land afterwards and paint the wrong level.
    if (peerKey == _lastPeerKey &&
        _inFlightPeerKey == null &&
        inputKey != _lastSyncKey &&
        _paintedAny) {
      // Peers unchanged; only viewer / bearing bucket moved — republish
      // sizes from the icons already on the style, no icon reload.
      await _republishPerspective(
        style: style,
        level: level,
        selfUserId: selfUserId,
        selectedId: selectedId,
        viewerLat: viewerLat,
        viewerLng: viewerLng,
        cameraBearingDeg: cameraBearingDeg,
        syncKey: inputKey,
      );
      return;
    }

    final gen = ++_syncGen;
    _inFlightPeerKey = peerKey;
    _pendingViewerLat = viewerLat;
    _pendingViewerLng = viewerLng;
    _pendingBearingDeg = cameraBearingDeg;
    await _ensureLayers();
    if (_isStaleSync(gen)) {
      return;
    }

    // Style can remount before attachStyle; keep loader/embryo images ready.
    if (!_icons.hasStyleBytes(MapNativeLayerConstants.avatarLoaderImageId) ||
        !_icons.hasStyleBytes(MapNativeLayerConstants.embryoFallbackImageId)) {
      final embryos = await _icons.loadEmbryoAssets();
      if (embryos.isNotEmpty && _style == style) {
        try {
          await style.addImages(embryos);
          if (identical(_style, style)) {
            _icons.markOnStyle(embryos.keys);
          }
        } catch (e, st) {
          _log.warning('addImages (embryo sync) failed', e, st);
        }
      }
      final loader = await _icons.loadAvatarLoaderAsset();
      if (loader.isNotEmpty && _style == style) {
        try {
          await style.addImages(loader);
          if (identical(_style, style)) {
            _icons.markOnStyle(loader.keys);
          }
        } catch (e, st) {
          _log.warning('addImages (loader sync) failed', e, st);
        }
      }
      if (_disposed || gen != _syncGen) {
        return;
      }
    }

    final withPin = <FriendLocation>[...friends];
    if (searchPin != null &&
        searchPin.userId.isNotEmpty &&
        !withPin.any((f) => f.userId == searchPin.userId)) {
      withPin.add(searchPin);
    }

    final sid = selfUserId.trim();
    // Always paint "me" as a foot-anchored SymbolLayer pin (Local + Global).
    // PersistentAvatar hides once nativeSelfPinPainted is true.
    const keepNativeSelf = true;
    // Game overlay: drop self entirely, but remember the last pin so exit
    // restores it without a blank-self gap.
    final hiddenSelf = hideSelf && sid.isNotEmpty
        ? lastPaintedFriends.where((f) => f.userId == sid).firstOrNull
        : null;
    if (hideSelf) {
      withPin.removeWhere((f) => sid.isNotEmpty && f.userId == sid);
    } else if (sid.isNotEmpty &&
        _lastSyncLevel == level &&
        !withPin.any((f) => f.userId == sid)) {
      // Same rung only: pre-hatch Local omits self on purpose (Flutter hero
      // owns the embryo), so Global's self pin must not follow the pinch back.
      final prev = lastPaintedFriends.where((f) => f.userId == sid).firstOrNull;
      if (prev != null) {
        withPin.insert(0, prev);
      }
    }

    final List<FriendLocation> soloSource;
    final List<MapPresenceCluster> clusterSource;
    // Global with a known zoom is a crowd: every face its own spot
    // ([MapCrowdLayout], below). Piles are folded only before the map
    // knows its zoom.
    final crowdZoom = level == MapZoomLevel.global ? cameraZoom : null;
    if (crowdZoom != null) {
      soloSource = withPin;
      clusterSource = clusters;
      _localSlots.clear();
      _localUnplaced = const [];
    } else if (level == MapZoomLevel.global) {
      final grouped = MapCoincidentGroups.apply(
        solos: withPin,
        existingClusters: clusters,
        selfUserId: selfUserId,
        // Only before the camera's zoom is known (with it, Global is a
        // crowd): pins at the exact same point fold into one pile.
        cellDegrees: MapCoincidentGroups.epsilonDegrees,
        extraFaceCellId: clusterInjectUser == null ? null : clusterInjectCellId,
        posterIds: posterIds,
      );
      soloSource = grouped.solos;
      clusterSource = grouped.clusters;
      _localSlots.clear();
      _localUnplaced = const [];
    } else {
      // Local: placed round you further down, once this sync is not held
      // (a held one must leave the places and their real rows alone).
      soloSource = withPin;
      clusterSource = const [];
    }

    final syncKey = _syncInputKey(
      friends: soloSource,
      clusters: clusterSource,
      level: level,
      selfUserId: selfUserId,
      selectedId: selectedId,
      selectedHint: selectedHint,
      searchPin: searchPin,
      clusterInjectUser: clusterInjectUser,
      clusterInjectCellId: clusterInjectCellId,
      pinSelfOnMap: pinSelfOnMap,
      viewerLat: viewerLat,
      viewerLng: viewerLng,
      cameraZoom: _keyZoom(level, cameraZoom),
      cameraBearingDeg: cameraBearingDeg,
      nudgeUserIds: nudgeUserIds,
      reachNpcIds: reachNpcIds,
      posterIds: posterIds,
    );
    if (syncKey == _lastSyncKey && _paintedAny) {
      return;
    }

    // Global skips NPCs (Local leftovers look huge at overview zoom).
    final solosForSpecs = level == MapZoomLevel.global
        ? [
            for (final f in soloSource)
              if (!f.isNpc) f,
          ]
        : soloSource;

    // Empty list mid-pinch/bucket race: hold last good GeoJSON — but never
    // across a Local↔Global rung change (keeps Global clusters on Local).
    final levelChanged =
        (_lastSyncLevel != null && _lastSyncLevel != level) ||
        (_lastSyncSelfId != null && _lastSyncSelfId != sid);
    // Self was just hidden: holding the last GeoJSON would keep its pin.
    final selfDropped =
        hideSelf && sid.isNotEmpty && lastSoloSpecs.any((s) => s.userId == sid);
    final intentionalEmpty =
        allowEmpty ||
        selfDropped ||
        (friends.isEmpty &&
            clusters.isEmpty &&
            searchPin == null &&
            sid.isEmpty);
    if (!levelChanged &&
        solosForSpecs.isEmpty &&
        clusterSource.isEmpty &&
        !intentionalEmpty &&
        (lastSoloSpecs.isNotEmpty || lastClusterSpecs.isNotEmpty)) {
      // Hold previous GeoJSON; self ownership updates on next non-empty sync.
      _trace(
        () =>
            'hold: empty snapshot level=${level.name} '
            'solos=${lastSoloSpecs.length}',
      );
      _releaseInFlightIfOwner(gen);
      return;
    }

    // Self-only mid-race (ensureSelf always injects self): hold peers.
    final peerSolos = [
      for (final f in solosForSpecs)
        if (sid.isEmpty || f.userId != sid) f,
    ];
    final lastHadPeers =
        lastSoloSpecs.any((s) => sid.isEmpty || s.userId != sid) ||
        lastClusterSpecs.isNotEmpty;
    if (!levelChanged &&
        !allowEmpty &&
        !selfDropped &&
        peerSolos.isEmpty &&
        clusterSource.isEmpty &&
        lastHadPeers &&
        solosForSpecs.isNotEmpty) {
      _trace(
        () =>
            'hold: self-only snapshot level=${level.name} '
            'prevSolos=${lastSoloSpecs.length}',
      );
      _releaseInFlightIfOwner(gen);
      return;
    }

    final paintViewerLat = _pendingViewerLat ?? viewerLat;
    final paintViewerLng = _pendingViewerLng ?? viewerLng;
    final paintBearing = _pendingBearingDeg ?? cameraBearingDeg;
    // Local: people near you stand in places round you. The tapped pin and
    // a searched one are never the ones hidden behind "+N".
    final List<FriendLocation> paintSolos;
    if (level == MapZoomLevel.local) {
      _localUnplaced = solosForSpecs;
      _localZoom = cameraZoom;
      _localKeepIds = {?selectedId, ?searchPin?.userId};
      paintSolos = _placeLocal(
        friends: solosForSpecs,
        selfUserId: sid,
        viewerLat: paintViewerLat,
        viewerLng: paintViewerLng,
      );
      _paintedSlotted = _localSlots.slotted;
      _paintedHidden = _localSlots.hidden;
    } else {
      paintSolos = solosForSpecs;
    }
    // Global crowd: only you and a searched player stay pins at their exact
    // spot (the crowd keeps those free); everyone else is a crowd face.
    final pinnedIds = {?sid.isEmpty ? null : sid, ?searchPin?.userId};
    final List<WorldNativeSymbolSpec>? crowdSpecs;
    final List<FriendLocation> soloPins;
    if (crowdZoom != null) {
      soloPins = [
        for (final f in paintSolos)
          if (pinnedIds.contains(f.userId)) f,
      ];
      final water = waterAt == null ? null : await waterAt();
      if (_disposed || gen != _syncGen) {
        _trace(() => 'stale after drawn water (gen=$gen now=$_syncGen)');
        _releaseInFlightIfOwner(gen);
        return;
      }
      final placement = MapCrowdLayout.place(
        clusters: clusterSource,
        zoom: crowdZoom,
        selfUserId: sid,
        solos: [
          for (final f in paintSolos)
            if (!pinnedIds.contains(f.userId)) f,
        ],
        pinned: [
          for (final f in soloPins)
            (
              id: f.userId,
              lat: f.latitude,
              lng: f.longitude,
              // Room for the pin selected (bigger) either way, so selecting
              // or letting go of it never moves the crowd.
              size:
                  WorldMarkerMetrics.worldMarkerBase *
                  MapClusterConstants.worldSelfMarkerScale *
                  MapClusterConstants.worldSelectedScale,
            ),
        ],
        injectUser: clusterInjectUser,
        injectCellId: clusterInjectCellId,
        posterIds: posterIds,
        // The last layout: a block whose people did not change keeps its
        // spots at the same zoom step.
        previous: _lastCrowd,
        maxFaces: MapNativeLayerConstants.maxPaintedClusterSymbols,
        countryAt: MapCountryGrid.current?.countryAt,
        waterAt: water,
      );
      _lastCrowd = placement;
      _crowdPinnedIds = {for (final f in soloPins) f.userId};
      crowdSpecs = WorldNativeGeoJson.buildCrowdSpecs(
        placement: placement,
        selectedId: selectedId,
        nudgeUserIds: nudgeUserIds,
      );
    } else {
      soloPins = paintSolos;
      crowdSpecs = null;
      _crowdPinnedIds = null;
    }
    // Perspective is Local-only. Never feed viewer GPS into Global specs.
    final soloSpecs = WorldNativeGeoJson.buildSoloSpecs(
      friends: soloPins,
      level: level,
      selfUserId: selfUserId,
      selectedId: selectedId,
      selectedHint: selectedHint,
      viewerLat: level == MapZoomLevel.local ? paintViewerLat : null,
      viewerLng: level == MapZoomLevel.local ? paintViewerLng : null,
      cameraBearingDeg: level == MapZoomLevel.local ? paintBearing : null,
      ownNpcIds: ownNpcIds,
      slottedIds: level == MapZoomLevel.local
          ? _localSlots.slotted
          : const <String>{},
      // Measured on real positions: one drawn in a place round you is
      // further out than it stands.
      inReachNpcIds: level == MapZoomLevel.local ? reachNpcIds : null,
      // Piles away from you stand side by side instead of on each other,
      // and step aside from anyone in a place round you.
      offsetXById: level == MapZoomLevel.local
          ? LocalStackFan.offsets(
              friends: paintSolos,
              zoom: cameraZoom,
              skipIds: {?sid.isEmpty ? null : sid},
              fixedIds: _localSlots.slotted,
              cameraBearingDeg: paintBearing ?? 0,
              pitchDeg: MapViewportConstants.localPitch,
            )
          : const {},
    );
    final crowd = crowdSpecs;
    final clusterSpecs =
        crowd ??
        (level == MapZoomLevel.global
            ? WorldNativeGeoJson.buildClusterSpecs(
                clusters: clusterSource,
                selectedId: selectedId,
                injectUser: clusterInjectUser,
                injectCellId: clusterInjectCellId,
                nudgeUserIds: nudgeUserIds,
              )
            : const <WorldNativeSymbolSpec>[]);
    final localMore = level == MapZoomLevel.local
        ? WorldNativeGeoJson.buildLocalMoreSpec(
            center: _localSlots.center,
            hidden: _localSlots.hidden,
            zoom: cameraZoom,
            cameraBearingDeg: paintBearing ?? 0,
          )
        : null;
    final moreSpecs = [
      if (crowd == null)
        ...WorldNativeGeoJson.buildMoreBadgeSpecs(
          clusters: clusterSource,
          faceSpecs: clusterSpecs,
        )
      else if (_lastCrowd case final placed?)
        ...WorldNativeGeoJson.buildCrowdMoreSpecs(placement: placed),
      ?localMore,
    ];
    await _ensureMoreImages(style, moreSpecs);
    if (_disposed || gen != _syncGen) {
      return;
    }

    // "Me" folded into a pile is still a painted friend: taps, the same-rung
    // restore and the hide-self bookkeeping all look here.
    final foldedSelf =
        sid.isNotEmpty &&
            hiddenSelf == null &&
            !paintSolos.any((f) => f.userId == sid)
        ? withPin.where((f) => f.userId == sid).firstOrNull
        : null;
    lastPaintedFriends = [?hiddenSelf, ...paintSolos, ?foldedSelf];

    WorldNativeSymbolSpec patch(WorldNativeSymbolSpec s) {
      if (_icons.hasStyleBytes(s.imageId) ||
          s.imageId.startsWith('noa-embryo-') ||
          s.imageId == MapNativeLayerConstants.avatarLoaderImageId) {
        return s;
      }
      // URL or hatched-without-URL → loader. Embryo asset only for true embryos.
      final hasUrl = (s.avatar.networkUrl?.trim() ?? '').isNotEmpty;
      final fallbackId = s.avatar.useAsset && !hasUrl
          ? MapNativeLayerConstants.embryoFallbackImageId
          : MapNativeLayerConstants.avatarLoaderImageId;
      // Placeholders are full-size images; drawn the size of the pin.
      return s.withImage(
        fallbackId,
        imagePx: MapNativeLayerConstants.iconLayoutReferencePx,
      );
    }

    // Publish loader/embryo placeholders first so Global self counts as painted
    // while network icons load (avoids dual PersistentAvatar + GPS pin).
    final quickSolos = [for (final s in soloSpecs) patch(s)];
    // A Global crowd face shows once its picture is on the style, never as a
    // loader that is then swapped (that swap reads as flicker).
    // A picture that failed to load draws the usual fallback instead, so
    // nobody stays invisible; a face already drawn stays while its picture
    // is tried again.
    bool drawable(WorldNativeSymbolSpec s) =>
        crowd == null ||
        s.kind != 'cluster' ||
        _icons.hasStyleBytes(s.imageId) ||
        _icons.failedRecently(s.imageId) ||
        _crowdDrawnIds.contains(s.userId);
    final quickClusters = [
      for (final s in clusterSpecs)
        if (drawable(s)) patch(s),
    ];
    _crowdDrawnIds = crowd == null
        ? const {}
        : {
            for (final s in quickClusters)
              if (s.kind == 'cluster') s.userId,
          };
    lastSoloSpecs = quickSolos;
    lastClusterSpecs = quickClusters;
    lastMoreSpecs = moreSpecs;
    // A full block's "+N" (a tap flies to its city) is found by cellId.
    lastPaintedClusters = [
      ...clusterSource,
      if (crowd != null) ...?_lastCrowd?.piles,
    ];
    try {
      await _publishSolos(style, quickSolos);
      await _setSource(
        style,
        id: MapNativeLayerConstants.clusterSourceId,
        data: WorldNativeGeoJson.encode([...quickClusters, ...moreSpecs]),
      );
      onFacesPublished?.call();
      _trace(
        () =>
            'quick publish solos=${quickSolos.length} '
            'clusters=${quickClusters.length} '
            'sizes=${quickSolos.map((q) => q.iconSize.toStringAsFixed(2)).join(',')}',
      );
    } catch (e, st) {
      _log.warning('updateGeoJsonSource (quick) failed', e, st);
    }
    // Hide PersistentAvatar once native self has its real picture — the loader
    // does not count, or the ready Flutter hero is swapped for a spinner.
    if (keepNativeSelf &&
        sid.isNotEmpty &&
        (quickSolos.any((s) => s.userId == sid) ||
            quickClusters.any((s) => s.userId == sid)) &&
        isSelfPinPainted(sid)) {
      onSelfPublished?.call();
    }
    if (_disposed || gen != _syncGen) {
      return;
    }

    // Self icon first so Global pin survives cancelled peer downloads.
    // Self may be a pile face (folded) rather than a solo: same priority.
    final selfSolo = sid.isEmpty
        ? null
        : (soloSpecs.where((s) => s.userId == sid).firstOrNull ??
              clusterSpecs.where((s) => s.userId == sid).firstOrNull);
    if (selfSolo != null) {
      final selfImages = await _icons.ensureIcons([
        (
          userId: selfSolo.userId,
          avatar: selfSolo.avatar,
          hasNudge: selfSolo.hasNudge,
        ),
      ]);
      // Commit before the stale check: ensureIcons already marked these ids
      // as on the style, so skipping addImages left the self pin blank.
      final selfAdded = await _commitLoadedIcons(style, selfImages, 'self');
      if (_disposed || gen != _syncGen) {
        _trace(() => 'stale after self icon (gen=$gen now=$_syncGen)');
        await _showAddedPictures(style);
        return;
      }
      if (!selfAdded) {
        // Keep loader GeoJSON — missing style images paint as blank pins.
        _inFlightPeerKey = null;
        return;
      }
      final selfPatched = [for (final s in soloSpecs) patch(s)];
      lastSoloSpecs = selfPatched;
      try {
        await _publishSolos(style, selfPatched);
      } catch (e, st) {
        _log.warning('updateGeoJsonSource (self) failed', e, st);
      }
      if (_disposed || gen != _syncGen) {
        return;
      }
      // Real self picture is up — hand over from the Flutter hero now, not
      // after every NPC icon has loaded.
      if (keepNativeSelf && isSelfPinPainted(sid)) {
        onSelfPublished?.call();
      }
    }

    final iconSpecs = [
      for (final s in [...soloSpecs, ...clusterSpecs])
        if (sid.isEmpty || s.userId != sid)
          (userId: s.userId, avatar: s.avatar, hasNudge: s.hasNudge),
    ];
    final newImages = await _icons.ensureIcons(iconSpecs);
    _planIconRetry(loadedAny: newImages.isNotEmpty);
    // Same as self: commit loaded icons even when this sync went stale.
    final peersAdded = await _commitLoadedIcons(style, newImages, 'peers');
    if (_disposed || gen != _syncGen) {
      _trace(() => 'stale after peer icons (gen=$gen now=$_syncGen)');
      await _showAddedPictures(style);
      return;
    }
    if (!peersAdded) {
      // Keep loader/embryo placeholders already published above.
      _inFlightPeerKey = null;
      return;
    }

    final patchedSolos = [for (final s in soloSpecs) patch(s)];
    final patchedClusters = [
      for (final s in clusterSpecs)
        if (drawable(s)) patch(s),
    ];

    try {
      await _publishSolos(style, patchedSolos);
      await _setSource(
        style,
        id: MapNativeLayerConstants.clusterSourceId,
        data: WorldNativeGeoJson.encode([...patchedClusters, ...moreSpecs]),
      );
    } catch (e, st) {
      _log.warning('updateGeoJsonSource failed', e, st);
      if (gen == _syncGen) {
        _inFlightPeerKey = null;
      }
      return;
    }
    if (_disposed || gen != _syncGen) {
      return;
    }

    _trace(
      () =>
          'painted solos=${patchedSolos.length} clusters=${patchedClusters.length} '
          'loaders=${patchedSolos.where((q) => q.imageId == MapNativeLayerConstants.avatarLoaderImageId).length}',
    );
    lastSoloSpecs = patchedSolos;
    lastClusterSpecs = patchedClusters;
    onFacesPublished?.call();
    _lastSyncKey = syncKey;
    _lastPeerKey = peerKey;
    _inFlightPeerKey = null;
    _lastSyncLevel = level;
    _lastSyncSelfId = sid;

    // Evict stale avatar style images (keep embryos/loader + currently painted).
    final keepIds = <String>{
      for (final s in patchedSolos) s.imageId,
      for (final s in patchedClusters) s.imageId,
    };
    // Diagnostic (iOS players vanished until re-login): painted pins whose
    // icon the cache does not hold draw blank. Players only — NPC and
    // embryo icons come from assets.
    final blank = [
      for (final s in patchedSolos)
        if (s.userId != selfUserId &&
            !s.imageId.startsWith('noa-embryo-') &&
            s.imageId != MapNativeLayerConstants.avatarLoaderImageId &&
            !_icons.hasStyleBytes(s.imageId))
          s.userId,
    ];
    if (blank.isNotEmpty) {
      _log.info(
        '[MAP_ICONS] ${blank.length} painted pin(s) have no cached icon: '
        '${blank.take(5).join(',')}',
      );
    }
    final evicted = _icons.pruneUnusedAvatarImages(keepIds);
    if (evicted.isNotEmpty) {
      _log.info('[MAP_ICONS] pruned ${evicted.length} unused icon(s)');
    }
    for (final id in evicted) {
      try {
        await style.removeImage(id);
      } catch (e, st) {
        _log.fine('removeImage($id) failed', e, st);
      }
    }
  }

  /// Publishes solo pins: self to its own source (drawn on top), the rest below.
  Future<void> _publishSolos(
    StyleController style,
    List<WorldNativeSymbolSpec> specs,
  ) async {
    List<WorldNativeSymbolSpec> group(int depth) => [
      for (final s in specs)
        if (s.depthLayer == depth) s,
    ];
    await _setSource(
      style,
      id: MapNativeLayerConstants.soloSelfSourceId,
      data: WorldNativeGeoJson.encode(
        group(MapNativeLayerConstants.soloDepthSelf),
      ),
    );
    await _setSource(
      style,
      id: MapNativeLayerConstants.soloSourceId,
      data: WorldNativeGeoJson.encode(
        group(MapNativeLayerConstants.soloDepthFront),
      ),
    );
  }

  /// Mark GeoJSON dirty so the next [sync] republishes.
  void invalidateSyncKey() {
    _lastSyncKey = null;
    _lastPeerKey = null;
    _inFlightPeerKey = null;
    _pendingViewerLat = null;
    _pendingViewerLng = null;
    // Keep _lastSyncLevel: the next sync compares it against the new rung so a
    // Local↔Global change never holds the old GeoJSON (240px self / Local NPCs
    // painted on Global until a non-empty batch lands).
  }

  /// True when self has a published pin — a solo or a pile face — with real
  /// style image bytes.
  bool isSelfPinPainted(String selfUserId) {
    final s = selfSpec(selfUserId);
    if (s == null) {
      return false;
    }
    // Need real style bytes; pending imageIds leave a blank GPS pin, and
    // the loader is only a spinner.
    return s.imageId != MapNativeLayerConstants.avatarLoaderImageId &&
        _icons.hasStyleBytes(s.imageId);
  }

  /// Self's published spec: its solo pin, else its face in a Global pile.
  WorldNativeSymbolSpec? selfSpec(String selfUserId) {
    final id = selfUserId.trim();
    if (id.isEmpty) {
      return null;
    }
    return lastSoloSpecs.where((s) => s.userId == id).firstOrNull ??
        lastClusterSpecs.where((s) => s.userId == id).firstOrNull;
  }

  /// Hit-test symbol layers at a map-local screen point.
  ///
  /// Multiple symbols can overlap the tap (self pin sits on neighbors at the
  /// same GPS). Pick the face whose center is nearest, normalized by icon size,
  /// so the slightly-larger self pin never swallows taps meant for others.
  Future<WorldNativeSymbolSpec?> hitTest(
    MapController controller,
    Offset mapLocal,
  ) async {
    try {
      final features = await controller.queryRenderedFeatures(
        QueryGeometry.point(mapLocal),
        layerIds: MapNativeLayerConstants.hitTestLayerIds,
      );
      final candidates = <WorldNativeSymbolSpec>[];
      WorldNativeSymbolSpec? synthetic;
      for (final f in features) {
        final props = f.properties;
        final userId = props['userId']?.toString();
        if (userId == null || userId.isEmpty) {
          continue;
        }
        final kind = props['kind']?.toString() ?? 'solo';
        final pool = switch (kind) {
          'cluster' => lastClusterSpecs,
          MapMoreBadge.kind => lastMoreSpecs,
          _ => lastSoloSpecs,
        };
        final match = pool.where((s) => s.userId == userId).firstOrNull;
        if (match != null) {
          candidates.add(match);
          continue;
        }
        synthetic ??= WorldNativeSymbolSpec(
          featureId: 'hit-$userId',
          userId: userId,
          latitude: 0,
          longitude: 0,
          imageId:
              props['icon']?.toString() ??
              MapNativeLayerConstants.embryoFallbackImageId,
          iconSize: 1,
          offsetX: 0,
          offsetY: 0,
          kind: kind,
          name: props['name']?.toString() ?? '',
          selected: props['selected'] == 1,
          sortKey: 0,
          avatar: const WorldMarkerAvatar(
            assetPath: 'assets/images/embryo/stage_0.png',
          ),
          cellId: props['cellId']?.toString(),
        );
      }
      if (candidates.length == 1) {
        return candidates.first;
      }
      if (candidates.length > 1) {
        return _nearestSpecToTap(controller, mapLocal, candidates) ??
            candidates.first;
      }
      if (synthetic != null) {
        return synthetic;
      }
    } catch (e, st) {
      _log.fine('queryRenderedFeatures failed', e, st);
    }
    // Feature queries flaky on some builds; use screen-rect from last specs.
    return _hitTestByScreenRect(controller, mapLocal);
  }

  /// Nearest spec by normalized face-center distance (distance ÷ half size).
  WorldNativeSymbolSpec? _nearestSpecToTap(
    MapController controller,
    Offset mapLocal,
    List<WorldNativeSymbolSpec> specs,
  ) {
    try {
      final screens = controller.toScreenLocations([
        for (final s in specs) Geographic(lat: s.latitude, lon: s.longitude),
      ]);
      WorldNativeSymbolSpec? best;
      var bestScore = double.infinity;
      for (var i = 0; i < specs.length; i++) {
        final s = specs[i];
        final logical = s.drawnPx;
        final half = (logical / 2).clamp(10.0, 130.0);
        final center = Offset(
          screens[i].dx + s.offsetX,
          screens[i].dy + s.offsetY - logical / 2,
        );
        final score = (center - mapLocal).distance / half;
        if (score < bestScore) {
          bestScore = score;
          best = s;
        }
      }
      return best;
    } catch (e, st) {
      _log.fine('nearestSpecToTap failed', e, st);
      return null;
    }
  }

  /// Screen rect (map-local) of the painted self pin — the "Open
  /// Attributes" spotlight after the hatch, when the Flutter hero is hidden
  /// and the map draws "me". Null when no self pin is painted.
  Rect? selfFaceRect(MapController controller) {
    final sid = _lastSyncSelfId;
    if (sid == null || sid.isEmpty) {
      return null;
    }
    final self = lastSoloSpecs.where((s) => s.userId == sid).firstOrNull;
    if (self == null) {
      return null;
    }
    try {
      final screen = controller.toScreenLocations([
        Geographic(lat: self.latitude, lon: self.longitude),
      ]).single;
      return _specFaceRect(self, screen);
    } catch (e, st) {
      _log.fine('selfFaceRect failed', e, st);
      return null;
    }
  }

  /// Drawn box (map-local) of [userId]'s painted face, solo or in a pile:
  /// where the profile card's avatar takes off from and lands again. Null
  /// when that face is not painted.
  Rect? drawnFaceRect(MapController controller, String userId) {
    final spec = selfSpec(userId);
    if (spec == null) {
      return null;
    }
    try {
      final screen = controller.toScreenLocations([
        Geographic(lat: spec.latitude, lon: spec.longitude),
      ]).single;
      final logical = spec.drawnPx;
      // icon-anchor bottom: the feet sit on the point (plus the offset).
      return Rect.fromLTWH(
        screen.dx + spec.offsetX - logical / 2,
        screen.dy + spec.offsetY - logical,
        logical,
        logical,
      );
    } catch (e, st) {
      _log.fine('drawnFaceRect failed', e, st);
      return null;
    }
  }

  /// Face box of one painted pin at [screen] (same geometry as hit tests).
  static Rect _specFaceRect(WorldNativeSymbolSpec s, Offset screen) {
    final logical = s.drawnPx;
    final half = (logical * 0.55).clamp(12.0, 130.0);
    return Rect.fromCenter(
      center: Offset(
        screen.dx + s.offsetX,
        screen.dy + s.offsetY - logical / 2,
      ),
      width: half * 2,
      height: logical * 1.1,
    );
  }

  /// A sync that was overtaken still added its pictures to the style, but
  /// publishes no pins. The pins on the map came from the newer sync, which
  /// had to draw the loader for every face not on the style yet, and it may
  /// have nothing left to load, so it would never swap them. Swap them
  /// here: every published pin whose own picture is on the style now shows
  /// it.
  Future<void> _showAddedPictures(StyleController style) async {
    if (_disposed || !identical(_style, style)) {
      return;
    }
    var changed = false;
    WorldNativeSymbolSpec withPicture(WorldNativeSymbolSpec s) {
      final own = WorldMarkerIconCache.imageIdFor(
        userId: s.userId,
        avatar: s.avatar,
        hasNudge: s.hasNudge,
      );
      if (own == s.imageId || !_icons.hasStyleBytes(own)) {
        return s;
      }
      changed = true;
      return s.withImage(
        own,
        imagePx: WorldMarkerIconCache.imagePxFor(s.avatar),
      );
    }

    final solos = [for (final s in lastSoloSpecs) withPicture(s)];
    final clusters = [for (final s in lastClusterSpecs) withPicture(s)];
    if (!changed) {
      return;
    }
    lastSoloSpecs = solos;
    lastClusterSpecs = clusters;
    try {
      await _publishSolos(style, solos);
      // A newer sync published its own pins meanwhile: those are right,
      // these would put older piles back over them.
      if (!identical(lastSoloSpecs, solos) ||
          !identical(lastClusterSpecs, clusters)) {
        return;
      }
      await _setSource(
        style,
        id: MapNativeLayerConstants.clusterSourceId,
        data: WorldNativeGeoJson.encode([...clusters, ...lastMoreSpecs]),
      );
      onFacesPublished?.call();
    } catch (e, st) {
      _log.warning('updateGeoJsonSource (added pictures) failed', e, st);
    }
  }

  /// Adds the "+N" pill images [specs] need that the style lacks.
  Future<void> _ensureMoreImages(
    StyleController style,
    List<WorldNativeSymbolSpec> specs,
  ) async {
    final images = <String, Uint8List>{};
    for (final s in specs) {
      if (_moreImagesOnStyle.contains(s.imageId) ||
          images.containsKey(s.imageId)) {
        continue;
      }
      try {
        images[s.imageId] = await MapMoreBadge.render(s.name);
      } catch (e, st) {
        _log.warning('more badge render failed', e, st);
      }
    }
    if (images.isEmpty || _style != style) {
      return;
    }
    try {
      await style.addImages(images);
      // The style was replaced meanwhile: these went to the old one.
      if (!identical(_style, style)) {
        return;
      }
      _moreImagesOnStyle.addAll(images.keys);
    } catch (e, st) {
      _log.warning('addImages (more badges) failed', e, st);
    }
  }

  WorldNativeSymbolSpec? _hitTestByScreenRect(
    MapController controller,
    Offset mapLocal,
  ) {
    final specs = [...lastSoloSpecs, ...lastClusterSpecs, ...lastMoreSpecs];
    if (specs.isEmpty) {
      return null;
    }
    try {
      final points = [
        for (final s in specs) Geographic(lat: s.latitude, lon: s.longitude),
      ];
      final screens = controller.toScreenLocations(points);
      WorldNativeSymbolSpec? best;
      var bestD = double.infinity;
      for (var i = 0; i < specs.length; i++) {
        final s = specs[i];
        final logical = s.drawnPx;
        final half = (logical * 0.55).clamp(12.0, 130.0);
        // icon-anchor bottom = foot at geo; offset moves face center.
        final center = Offset(
          screens[i].dx + s.offsetX,
          screens[i].dy + s.offsetY - logical / 2,
        );
        final rect = Rect.fromCenter(
          center: center,
          width: half * 2,
          height: logical * 1.1,
        );
        if (!rect.contains(mapLocal)) {
          continue;
        }
        // Normalize by half size — the bigger self pin must not win ties
        // against smaller neighbors at the same GPS.
        final d = (center - mapLocal).distance / half;
        if (d < bestD) {
          bestD = d;
          best = s;
        }
      }
      return best;
    } catch (e, st) {
      _log.fine('screen-rect native hit failed', e, st);
      return null;
    }
  }

  /// The map view was torn down (location off) while this page lives on.
  /// Drop the dead style and every published pin so the self pin no longer
  /// counts as painted; [attachStyle] starts over when the map returns.
  void detachStyle() {
    _style = null;
    _layersReady = false;
    _sourceData.clear();
    _syncGen++;
    _icons.forgetStyleImages();
    lastSoloSpecs = const [];
    lastClusterSpecs = const [];
    lastMoreSpecs = const [];
    _moreImagesOnStyle.clear();
    lastPaintedClusters = const [];
    _lastCrowd = null;
    _crowdDrawnIds = const {};
    _crowdPinnedIds = null;
    _lastSyncKey = null;
    _lastPeerKey = null;
    _inFlightPeerKey = null;
  }

  void dispose() {
    _disposed = true;
    _iconRetryTimer?.cancel();
    _iconRetryTimer = null;
    _inFlightPeerKey = null;
    _style = null;
  }
}
