import 'dart:math' as math;

import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/map_coincident_groups.dart';
import 'package:noa/features/world/utils/map_crowd_blocks.dart';
import 'package:noa/features/world/utils/map_crowd_placement.dart';
import 'package:noa/models/friend_search_user.dart';

export 'package:noa/features/world/utils/map_crowd_blocks.dart'
    show CountryAt, WaterAt;
export 'package:noa/features/world/utils/map_crowd_placement.dart';

part 'map_crowd_spiral.dart';

/// Global map as a crowd of blocks (spec: `specs/global_map_blocks.spec.md`).
///
/// A block is one country's land inside one 10° square
/// ([MapCrowdBlocks.degreesFor]). Each block picks the biggest avatar size at which all its people
/// fit ([MapClusterConstants.crowdBlockFacePx]). Each person stands on their
/// own point, or on the nearest free spot of a sunflower spiral round it
/// (no rows: a busy place looks like people gathered there), inside the
/// block and on its country. Only a block full at the smallest size leaves
/// people out; its "+N" group marker takes a spot of its own. So nobody
/// stands in the sea or another country, no two avatars overlap, and a
/// block's layout depends only on its own people.
abstract final class MapCrowdLayout {
  MapCrowdLayout._();

  /// Smallest gap (px) between two faces.
  static const double gapPx = MapClusterConstants.crowdGapPx;

  /// [zoom] rounded down to a half step.
  /// A hair added first: a camera reporting 3.4999999 (iOS turns altitude
  /// into zoom) still lays out at 3.5, not 3.0.
  static double layoutZoom(double zoom) =>
      ((zoom + 1e-6) * 2).floorToDouble() / 2;

  static MapCrowdPlacement place({
    required List<MapPresenceCluster> clusters,
    required double zoom,
    required String selfUserId,
    List<FriendLocation> solos = const [],
    List<({String id, double lat, double lng, double size})> pinned = const [],
    FriendSearchUser? injectUser,
    String? injectCellId,
    Set<String> posterIds = const {},
    MapCrowdPlacement? previous,
    CountryAt? countryAt,
    WaterAt? waterAt,
    int maxFaces = MapNativeLayerConstants.maxPaintedClusterSymbols,
  }) {
    final lz = layoutZoom(zoom);
    final projection = MapCrowdProjection(lz);
    final degrees = MapCrowdBlocks.degreesFor(lz);
    final selfId = selfUserId.trim();

    // Everyone once, in their block. You and pinned players are pins.
    final seen = <String>{
      if (selfId.isNotEmpty) selfId,
      for (final p in pinned)
        if (p.id.isNotEmpty) p.id,
    };
    final byBlock = <String, List<_Person>>{};
    final refs = <String, MapCrowdBlockRef>{};
    void add(FriendSearchUser u, String? cellId, double lat, double lng) {
      if (u.userId.isEmpty || !seen.add(u.userId)) {
        return;
      }
      var pLat = u.latitude ?? lat;
      var pLng = u.longitude ?? lng;
      // Nobody stands in the sea: a point off the coast (a snapped
      // location, a boat) moves to the nearest land.
      if (countryAt != null && countryAt(pLat, pLng) == 0) {
        final land = MapCrowdBlocks.nearestLand(pLat, pLng, countryAt);
        if (land != null) {
          (pLat, pLng) = land;
        }
      }
      final ref = MapCrowdBlocks.blockOf(pLat, pLng, countryAt, degrees);
      refs[ref.id] = ref;
      byBlock
          .putIfAbsent(ref.id, () => [])
          .add(
            _Person(
              user: u,
              cellId: cellId,
              lat: pLat,
              lng: pLng,
              tier: _tier(u, posterIds),
            ),
          );
    }

    final inject = injectUser;
    if (inject != null && injectCellId != null) {
      final home = clusters.where((c) => c.cellId == injectCellId).firstOrNull;
      if (home != null) {
        add(inject, home.cellId, home.latitude, home.longitude);
      }
    }
    for (final c in clusters) {
      for (final u in c.representatives) {
        add(u, c.cellId, c.latitude, c.longitude);
      }
    }
    for (final f in solos) {
      add(MapCoincidentGroups.toSearchUser(f), null, f.latitude, f.longitude);
    }

    // People the server counted but did not send, by the block of their
    // cell's middle.
    final unsent = <String, int>{};
    for (final c in clusters) {
      final missing = c.count - c.representatives.length;
      if (missing <= 0) {
        continue;
      }
      var (cLat, cLng) = (c.latitude, c.longitude);
      if (countryAt != null && countryAt(cLat, cLng) == 0) {
        (cLat, cLng) =
            MapCrowdBlocks.nearestLand(cLat, cLng, countryAt) ?? (cLat, cLng);
      }
      final ref = MapCrowdBlocks.blockOf(cLat, cLng, countryAt, degrees);
      refs[ref.id] = ref;
      byBlock.putIfAbsent(ref.id, () => []);
      unsent[ref.id] = (unsent[ref.id] ?? 0) + missing;
    }

    // Pins (yours, a searched player's) and the name under them.
    final pinBoxes = [
      for (final pin in pinned) ...[
        _Box(
          projection.x(pin.lng) - pin.size / 2,
          projection.y(pin.lat) - pin.size,
          projection.x(pin.lng) + pin.size / 2,
          projection.y(pin.lat),
        ),
        _Box(
          projection.x(pin.lng) - _pinLabelWidthPx / 2,
          projection.y(pin.lat),
          projection.x(pin.lng) + _pinLabelWidthPx / 2,
          projection.y(pin.lat) + _pinLabelBandPx,
        ),
      ],
    ];
    final pinKey = [
      // By drawn pixel at this zoom: GPS jitter (a pixel is ~10 km at the
      // world view) lays nothing out again.
      for (final p in pinned)
        '${p.id}@${projection.x(p.lng).round()},'
            '${projection.y(p.lat).round()},${p.size}',
    ].join(';');

    for (final people in byBlock.values) {
      people.sort((a, b) {
        final t = a.tier.compareTo(b.tier);
        return t != 0 ? t : a.user.userId.compareTo(b.user.userId);
      });
    }
    String keyOf(String id, String extra) => [
      lz,
      countryAt == null ? 'nogrid' : 'grid',
      unsent[id] ?? 0,
      pinKey,
      extra,
      for (final p in byBlock[id]!)
        '${p.user.userId}@${p.lat},${p.lng}#${p.tier}',
    ].join('|');

    // Faces stand anywhere on their own country, so blocks share one map:
    // [occupied] keeps every face (and "+N") already placed, map-wide.
    final occupied = _Occupancy(projection.world);
    void occupy(MapCrowdBlock b) {
      for (final f in b.faces) {
        occupied.add(
          projection.x(f.longitude) + f.offsetX,
          projection.y(f.latitude) + f.offsetY,
          f.sizePx,
        );
      }
      final m = b.marker;
      if (m != null) {
        occupied.add(
          projection.x(m.longitude) + m.offsetX,
          projection.y(m.latitude) + m.offsetY,
          m.sizePx,
        );
      }
    }

    bool fitsAgain(MapCrowdBlock b) {
      final m = b.marker;
      final water = waterAt;
      // Zoomed in, a face kept from before must not stand on drawn water
      // (the country grid let it, or the map was not drawn there yet).
      if (water != null &&
          b.faces.any(
            (f) =>
                !b.id.startsWith('0:') &&
                water(f.spotLatitude, f.spotLongitude),
          )) {
        return false;
      }
      return b.faces.every(
            (f) => occupied.free(
              projection.x(f.longitude) + f.offsetX,
              projection.y(f.latitude) + f.offsetY,
              f.sizePx,
              gapPx,
            ),
          ) &&
          (m == null ||
              occupied.free(
                projection.x(m.longitude) + m.offsetX,
                projection.y(m.latitude) + m.offsetY,
                m.sizePx,
                gapPx,
              ));
    }

    // Smallest countries choose first (Singapore, Qatar, Belgium at the
    // world view), so a bigger neighbour's crowd never takes the few spots
    // they have: no country with people is left empty. A block unchanged
    // since last time stays as it was (laid out again only if it now
    // collides).
    final room = {
      for (final id in byBlock.keys)
        id: MapCrowdRoom(
          refs[id]!,
          MapClusterConstants.crowdBlockFacePx.last,
          projection,
          countryAt,
        ).capacity(_roomCountCap),
    };
    final ids = byBlock.keys.toList()
      ..sort((a, b) {
        final r = room[a]!.compareTo(room[b]!);
        return r != 0 ? r : a.compareTo(b);
      });
    final blocks = <String, MapCrowdBlock>{};
    for (final id in ids) {
      final key = keyOf(id, '');
      final last = previous?.blocks[id];
      if (last != null && last.key == key && fitsAgain(last)) {
        blocks[id] = last;
        occupy(last);
        continue;
      }
      final block = _layBlock(
        ref: refs[id]!,
        key: key,
        people: byBlock[id]!,
        unsent: unsent[id] ?? 0,
        projection: projection,
        countryAt: countryAt,
        pinBoxes: pinBoxes,
        occupied: occupied,
        waterAt: waterAt,
        last: last != null && previous?.layoutZoom == lz ? last : null,
      );
      blocks[id] = block;
      occupy(block);
    }

    // The paint cap, smallest countries first: faces past it are not drawn
    // (they keep their spot so nothing else moves) and join their block's
    // "+N"; a block with no "+N" yet puts one on its first hidden face's
    // spot, so nobody is left out without a count.
    final faces = <MapCrowdFace>[];
    final slots = <String, (int, int)>{};
    for (final id in ids) {
      final b = blocks[id]!;
      final roomLeft = math.max(0, maxFaces - faces.length);
      var shown = b.faces;
      if (b.faces.length > roomLeft) {
        shown = b.faces.sublist(0, roomLeft);
        final hidden = b.faces.sublist(roomLeft);
        final spot = hidden.first;
        blocks[id] = MapCrowdBlock(
          id: b.id,
          // Never reused as is: once there is room again, the people hidden
          // here get their faces back.
          key: '${b.key}|cap',
          sizePx: b.sizePx,
          faces: shown,
          centerLatitude: b.centerLatitude,
          centerLongitude: b.centerLongitude,
          waiting: [for (final f in hidden) f.user, ...b.waiting],
          unsent: b.unsent,
          marker:
              b.marker ??
              MapCrowdMarker(
                latitude: spot.latitude,
                longitude: spot.longitude,
                sizePx: spot.sizePx,
                offsetX: spot.offsetX,
                offsetY: spot.offsetY,
                spotLatitude: spot.spotLatitude,
                spotLongitude: spot.spotLongitude,
              ),
        );
      }
      for (final f in shown) {
        faces.add(f);
        slots[f.user.userId] = (
          (projection.x(f.longitude) + f.offsetX).round(),
          (projection.y(f.latitude) + f.offsetY).round(),
        );
      }
    }
    return MapCrowdPlacement(
      faces: faces,
      layoutZoom: lz,
      slots: slots,
      blocks: blocks,
    );
  }

  static MapCrowdBlock _layBlock({
    required MapCrowdBlockRef ref,
    required String key,
    required List<_Person> people,
    required int unsent,
    required MapCrowdProjection projection,
    required CountryAt? countryAt,
    required List<_Box> pinBoxes,
    required _Occupancy occupied,
    required WaterAt? waterAt,
    required MapCrowdBlock? last,
  }) {
    const sizes = MapClusterConstants.crowdBlockFacePx;
    var lat = 0.0;
    var lng = 0.0;
    for (final p in people) {
      lat += p.lat;
      lng += p.lng;
    }
    final n = math.max(1, people.length);
    // Middle of its people (of its square when the server sent nobody).
    final center = people.isEmpty
        ? ((ref.south + ref.north) / 2, (ref.west + ref.east) / 2)
        : (lat / n, lng / n);
    // The biggest size whose room holds everyone; the spiral packs a little
    // looser than the count, so a smaller size is tried when someone is
    // left out.
    var first = sizes.length - 1;
    for (var i = 0; i < sizes.length; i++) {
      final room = MapCrowdRoom(ref, sizes[i], projection, countryAt);
      if (room.capacity(people.length) >= people.length) {
        first = i;
        break;
      }
    }
    _Laid? laid;
    for (var i = first; i < sizes.length; i++) {
      laid = _spiralFill(
        room: MapCrowdRoom(
          ref,
          sizes[i],
          projection,
          countryAt,
          waterAt: waterAt,
        ),
        center: center,
        people: people,
        pinBoxes: pinBoxes,
        occupied: occupied,
        keep: last != null && last.sizePx == sizes[i] ? last : null,
        needMarker: unsent > 0,
        // A size that leaves anyone out is thrown away for the next one.
        stopAtFirstMiss: i < sizes.length - 1,
      );
      if (laid.waiting.isEmpty) {
        break;
      }
    }
    final l = laid!;
    return MapCrowdBlock(
      id: ref.id,
      key: key,
      sizePx: l.room.size,
      faces: l.faces,
      centerLatitude: center.$1,
      centerLongitude: center.$2,
      waiting: l.waiting,
      unsent: unsent,
      marker: l.marker,
    );
  }

  /// Placed first in a block: people with a live post, friends, then
  /// everyone else. Selecting a face does not change this.
  static int _tier(FriendSearchUser u, Set<String> posterIds) {
    if (u.hasLivePost || posterIds.contains(u.userId)) {
      return 0;
    }
    if (u.relationship == FriendRequestStatus.friends) {
      return 1;
    }
    return 2;
  }
}

/// Counting a block's room stops here: past it, order no longer matters.
const int _roomCountCap = 200;

/// Height (px) of the band under a pin where a selected pin shows its name.
const double _pinLabelBandPx = 28;

/// Width (px) of that band.
const double _pinLabelWidthPx = 96;

class _Person {
  _Person({
    required this.user,
    required this.cellId,
    required this.lat,
    required this.lng,
    required this.tier,
  });

  final FriendSearchUser user;
  final String? cellId;
  final double lat;
  final double lng;
  final int tier;
}
