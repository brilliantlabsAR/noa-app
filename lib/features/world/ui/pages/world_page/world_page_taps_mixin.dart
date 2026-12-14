part of 'package:noa/features/world/ui/pages/world_page.dart';

/// Map taps and marker, cluster and native symbol hits.
mixin _WorldPageTapsMixin on ConsumerState<WorldPage>, _WorldPageStateMixin {
  /// Tap when MapLibre is [IgnorePointer]-wrapped (Flutter owns all hits).
  ///
  /// Hits the exact on-screen marker [Rect] (feet-anchored box), not a fat
  /// lat/lng radius — so Global self / peers only open when the sprite is tapped.
  ///
  /// [gestureLocal] is in the Flutter [GestureDetector] overlay's local space;
  /// convert to the MapLibre map widget before comparing [toScreenLocations].
  @override
  Future<void> _onFlutterMapTap(Offset gestureLocal) async {
    if (!mounted || _isDisposed) {
      return;
    }
    final controller = _controller;
    if (controller == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (tourFlowBlocksMapMarkerTaps(
      ref.read(postTabWalkthroughProvider).flow,
    )) {
      return;
    }
    final mapLocal = _gestureLocalToMapLocal(gestureLocal);
    final level = ref.read(mapZoomLevelNotifierProvider);
    final me = ref.read(userIdProvider)?.trim() ?? '';

    // Hit-test native SymbolLayer icons first.
    if (!_hideMapMarkersForMiniApp) {
      // A post bubble floats over the faces: it wins the tap.
      final postId = await _postBubbles.hitTest(controller, mapLocal);
      if (!mounted || _isDisposed) {
        return;
      }
      if (postId != null) {
        AppHaptics.tick();
        ref.read(postMapActionsProvider).openBubble(postId);
        return;
      }
      final nativeHit = await _nativeMarkers.hitTest(controller, mapLocal);
      if (!mounted || _isDisposed) {
        return;
      }
      // "+N" circle: list the pile. It is not a person, so it must never
      // fall through to the face hit tests below.
      if (nativeHit != null && nativeHit.kind == MapMoreBadge.kind) {
        // Local circle's "+N": everyone round you, NPCs included.
        final localPile = _nativeMarkers.localPile;
        if (localPile != null && nativeHit.cellId == localPile.cellId) {
          ref
              .read(mapPileMembersProvider.notifier)
              .open(localPile, withNpcs: true);
          return;
        }
        final pile = _nativeMarkers.lastPaintedClusters
            .where((c) => c.cellId == nativeHit.cellId)
            .firstOrNull;
        if (pile == null) {
          return;
        }
        if (level == MapZoomLevel.global &&
            MapCrowdPlacement.isBlockPile(pile.cellId)) {
          // A Global block's "+N": fly in to its people's city, where the
          // crowd has room for them (an empty-map tap goes back out).
          ref.read(mapPileMembersProvider.notifier).close();
          final size = _mapKey.currentContext?.size ?? Size.zero;
          final view = MapCrowdPlacement.cityView(
            pile,
            width: size.width,
            height: size.height,
          );
          unawaited(
            _focusOnFriend(lat: view.lat, lng: view.lng, zoom: view.zoom),
          );
          return;
        }
        ref.read(mapPileMembersProvider.notifier).open(pile);
        return;
      }
      // Any other map tap puts the pile list away.
      ref.read(mapPileMembersProvider.notifier).close();
      if (nativeHit != null && nativeHit.userId.isNotEmpty) {
        final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
        if (box != null) {
          // The face's own box, so its card can fly the avatar out of it.
          final face = _nativeMarkers.drawnFaceRect(
            controller,
            nativeHit.userId,
          );
          _handleMarkerTapDown(
            box.localToGlobal(mapLocal),
            faceUserId: nativeHit.userId,
            faceRect: face == null
                ? null
                : box.localToGlobal(face.topLeft) & face.size,
          );
        }
        final friend = _friendLocationForNativeHit(nativeHit);
        if (friend != null && _canTapMarker(friend, level)) {
          final selectedId = ref.read(mapMarkerUiProvider).selectedUserId;
          if (selectedId == friend.userId) {
            _handleMarkerSecondTap(friend);
          } else {
            _handleMarkerFirstTap(friend);
          }
          return;
        }
      }
    }

    // A Global crowd draws everyone but you and a searched player away from
    // their real point, and the native test above already covered those
    // faces: only the pins still stand where their rows say.
    final crowdPins = level == MapZoomLevel.global
        ? _nativeMarkers.crowdPinnedIds
        : null;
    final painted = _nativeMarkers.lastPaintedFriends.isNotEmpty
        ? _nativeMarkers.lastPaintedFriends
              .where(
                (f) =>
                    _canTapMarker(f, level) &&
                    (crowdPins == null || crowdPins.contains(f.userId)),
              )
              .toList(growable: false)
        : const <FriendLocation>[];

    // Nearest-face wins across solos AND cluster members (normalized by half
    // avatar size). The slightly-larger self pin must never swallow taps meant
    // for smaller neighbors at the same GPS.
    FriendLocation? hit;
    var hitScore = double.infinity;
    // Draw order for overlapping faces: selected > self > lower on screen,
    // matching [WorldMarkerMetrics.depthSortKey] — the pin the player sees on
    // top is the one their tap must open.
    var hitInFace = false;
    var hitDrawRank = -1;
    var hitDy = double.negativeInfinity;
    try {
      final selectedNow = ref.read(mapMarkerUiProvider).selectedUserId;
      if (painted.isNotEmpty) {
        final points = [
          for (final f in painted)
            Geographic(lat: f.latitude, lon: f.longitude),
        ];
        final screens = controller.toScreenLocations(points);
        final rankMap = WorldMarkerMetrics.rankIndexByUserId(painted);
        final viewer =
            ref.read(mapUserLocationNotifierProvider).value ??
            ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
        for (var i = 0; i < painted.length; i++) {
          final f = painted[i];
          final isSelf = me.isNotEmpty && f.userId.trim() == me;
          final avatarSize = WorldMarkerMetrics.avatarSize(
            level: level,
            friend: f,
            isSelected: selectedNow == f.userId,
            all: painted,
            isSelf: isSelf,
            rankIndexByUserId: rankMap,
            viewerLat: viewer?.latitude,
            viewerLng: viewer?.longitude,
            cameraBearingDeg: _bearingForLevel(level),
          );
          final feetAnchored = level == MapZoomLevel.local;
          final rect = WorldMarkerMetrics.markerScreenRect(
            foot: screens[i],
            size: WorldMarkerMetrics.hitSize(
              avatarSize,
              feetAnchored: feetAnchored,
            ),
          );
          if (!rect.contains(mapLocal)) {
            continue;
          }
          final center = Offset(screens[i].dx, screens[i].dy - avatarSize / 2);
          final score = (center - mapLocal).distance / (avatarSize / 2);
          final inFace = score <= 1.0;
          final drawRank = selectedNow == f.userId ? 2 : (isSelf ? 1 : 0);
          final bool better;
          if (inFace && hitInFace) {
            better =
                drawRank > hitDrawRank ||
                (drawRank == hitDrawRank && screens[i].dy > hitDy);
          } else if (inFace != hitInFace) {
            better = inFace;
          } else {
            better = score < hitScore;
          }
          if (better) {
            hitScore = score;
            hitInFace = inFace;
            hitDrawRank = drawRank;
            hitDy = screens[i].dy;
            hit = f;
          }
        }
      }

      // World clusters: evaluate even when a solo matched — the best face
      // overall wins (self pin often overlaps cluster piles at my GPS).
      // (Not for a crowd: its faces are not drawn in pile shapes.)
      if (level == MapZoomLevel.global && crowdPins == null) {
        // Hit-test the piles as painted (after the fold), so a solo or "me"
        // that joined a pile is found at its face, not at its own GPS.
        final paintedClusters = _nativeMarkers.lastPaintedClusters;
        final clusters = paintedClusters.isNotEmpty
            ? paintedClusters
            : ref.read(mapPresenceProvider).clusters;
        FriendSearchUser? clusterUser;
        var clusterScore = double.infinity;
        if (clusters.isNotEmpty) {
          // One batched conversion for all cluster feet (no per-cluster hops).
          final feet = controller.toScreenLocations([
            for (final c in clusters)
              Geographic(lat: c.latitude, lon: c.longitude),
          ]);
          for (var ci = 0; ci < clusters.length; ci++) {
            final c = clusters[ci];
            final foot = feet[ci];
            final visible = MapClusterAvatarRules.visibleAvatars(
              cluster: c,
              selectedUserId: selectedNow,
              maxSlots: MapClusterAvatarRules.maxVisibleForTier(c.tier),
            );
            if (visible.isEmpty) {
              continue;
            }
            const base = WorldMarkerMetrics.worldMarkerBase;
            final pileW = MapClusterPileLayout.hitWidthFor(
              visible.length,
              base,
            );
            final pileH = MapClusterPileLayout.hitHeightFor(
              visible.length,
              base,
            );
            final rect = WorldMarkerMetrics.markerScreenRect(
              foot: foot,
              size: Size(pileW, pileH),
            );
            if (!rect.contains(mapLocal)) {
              continue;
            }
            // Nearest pile face to the tap (icon-offset), size-normalized.
            final sizes = MapClusterPileLayout.sizesFor(visible.length, base);
            final xs = MapClusterPileLayout.offsetXs(sizes);
            final ys = MapClusterPileLayout.offsetYs(sizes, base);
            for (var vi = 0; vi < visible.length; vi++) {
              final u = visible[vi];
              final face = Offset(
                foot.dx + xs[vi],
                foot.dy + ys[vi] - sizes[vi] / 2,
              );
              final d = (face - mapLocal).distance / (sizes[vi] / 2);
              if (d < clusterScore) {
                clusterScore = d;
                clusterUser = u;
              }
            }
          }
        }
        if (clusterUser != null && clusterScore < hitScore) {
          final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
          if (box != null) {
            _handleMarkerTapDown(box.localToGlobal(mapLocal));
          }
          if (selectedNow == clusterUser.userId) {
            _handleClusterUserSecondTap(clusterUser);
          } else {
            _handleClusterUserFirstTap(clusterUser);
          }
          return;
        }
      }
    } catch (e, st) {
      _log.warning('Screen rect hit-test failed: $e', e, st);
    }

    if (hit == null) {
      _log.info(
        'Map tap miss level=$level painted=${painted.length} '
        'mapLocal=${mapLocal.dx.toStringAsFixed(1)},'
        '${mapLocal.dy.toStringAsFixed(1)}',
      );
      _clearSearchHighlight(recenterIfNeeded: true);
      _backToWorldView(level);
      return;
    }
    _log.info('Map tap hit user=${hit.userId} npc=${hit.isNpc} level=$level');
    final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null) {
      _handleMarkerTapDown(box.localToGlobal(mapLocal));
    }
    final selectedId = ref.read(mapMarkerUiProvider).selectedUserId;
    if (selectedId == hit.userId) {
      _handleMarkerSecondTap(hit);
    } else {
      _handleMarkerFirstTap(hit);
    }
  }

  /// GestureDetector overlay local → MapLibre map local (same Stack siblings,
  /// but convert via global so nested transform / padding cannot desync hits).
  Offset _gestureLocalToMapLocal(Offset gestureLocal) {
    final gestureBox =
        _gestureListenerKey.currentContext?.findRenderObject() as RenderBox?;
    final mapBox = _mapKey.currentContext?.findRenderObject() as RenderBox?;
    if (gestureBox == null || mapBox == null) {
      return gestureLocal;
    }
    return mapBox.globalToLocal(gestureBox.localToGlobal(gestureLocal));
  }

  void _handleMarkerTapDown(
    Offset globalPos, {
    String? faceUserId,
    Rect? faceRect,
  }) {
    ref
        .read(mapMarkerUiProvider.notifier)
        .recordTapDown(
          _computeOriginAlignment(globalPos),
          faceRect: faceRect,
          faceUserId: faceUserId,
        );
  }

  void _handleMarkerFirstTap(FriendLocation tapped) {
    // Someone drawn in a place round you: the card, distance and camera use
    // where they really are.
    final friend = _nativeMarkers.realPosition(tapped);
    final level = ref.read(mapZoomLevelNotifierProvider);
    final startsEncounter = WorldMarkerTapPolicy.npcStartsEncounterOnFirstTap(
      friend,
      level,
    );
    ref.read(mapMarkerUiProvider.notifier).handleFirstTap(friend, level);
    if (startsEncounter) {
      // Local NPC: its card opens in place (Talk / distance); the camera
      // stays put, so nothing has to release it when the card closes.
      return;
    }
    // Center + enlarge focused avatar / NPC (same size language as Local self).
    final selected = ref.read(mapMarkerUiProvider).selectedUserId;
    if (selected == friend.userId) {
      // Global keeps its zoom (no jump into a city).
      // A crowd face may stand a step beside its person: centre on the face
      // as drawn, so it stays under the finger.
      final spot = level == MapZoomLevel.global
          ? _nativeMarkers.crowdDrawnSpotOf(friend.userId, _controller!)
          : null;
      unawaited(
        _focusOnFriend(
          lat: spot?.$1 ?? friend.latitude,
          lng: spot?.$2 ?? friend.longitude,
          zoom: level == MapZoomLevel.global
              ? _cameraZoomOr(_currentZoom)
              : null,
        ),
      );
    }
  }

  void _handleMarkerSecondTap(FriendLocation friend) {
    ref
        .read(mapMarkerUiProvider.notifier)
        .handleSecondTap(
          _nativeMarkers.realPosition(friend),
          ref.read(mapZoomLevelNotifierProvider),
        );
  }

  void _handleClusterUserFirstTap(FriendSearchUser user) {
    final overrides = ref.read(friendRelationshipOverridesProvider);
    final challengeOverrides = ref.read(friendChallengeOverridesProvider);
    final friend = friendLocationFromSearchUser(
      user,
      overrides: overrides,
      challengeOverrides: challengeOverrides,
    );
    _handleMarkerFirstTap(friend);
  }

  void _handleClusterUserSecondTap(FriendSearchUser user) {
    final overrides = ref.read(friendRelationshipOverridesProvider);
    final challengeOverrides = ref.read(friendChallengeOverridesProvider);
    final friend = friendLocationFromSearchUser(
      user,
      overrides: overrides,
      challengeOverrides: challengeOverrides,
    );
    _handleMarkerSecondTap(friend);
  }

  FriendLocation? _friendLocationForNativeHit(WorldNativeSymbolSpec hit) {
    final fromPainted = _nativeMarkers.lastPaintedFriends
        .where((f) => f.userId == hit.userId)
        .firstOrNull;
    if (fromPainted != null) {
      return fromPainted;
    }
    if (_searchPin?.userId == hit.userId) {
      return _searchPin;
    }
    final overrides = ref.read(friendRelationshipOverridesProvider);
    final challengeOverrides = ref.read(friendChallengeOverridesProvider);
    final clusters = ref.read(mapPresenceProvider).clusters;
    for (final c in clusters) {
      final u = c.representatives
          .where((r) => r.userId == hit.userId)
          .firstOrNull;
      if (u != null) {
        // Its own point when the server sent one (build 117+), so the
        // camera goes to that person, not to the middle of their pile.
        return friendLocationFromSearchUser(
          u,
          latitude: u.latitude ?? c.latitude,
          longitude: u.longitude ?? c.longitude,
          overrides: overrides,
          challengeOverrides: challengeOverrides,
        );
      }
    }
    if (_clusterInjectUser?.userId == hit.userId) {
      return friendLocationFromSearchUser(
        _clusterInjectUser!,
        overrides: overrides,
        challengeOverrides: challengeOverrides,
      );
    }
    return null;
  }

  Alignment _computeOriginAlignment(Offset pos) {
    final box = _mapKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) {
      return Alignment.topCenter;
    }
    final local = box.globalToLocal(pos);
    final size = box.size;
    return Alignment(
      ((local.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
      ((local.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
    );
  }
}
