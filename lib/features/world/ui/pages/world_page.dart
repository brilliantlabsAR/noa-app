import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:logging/logging.dart';
import 'package:maplibre/maplibre.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/map_style_constants.dart';
import 'package:noa/core/constants/map_viewport_constants.dart';
import 'package:noa/core/utils/app_haptics.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/navigation/providers/shell_interaction_lock_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/posts/providers/post_map_bubbles_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/world/constants/map_cluster_constants.dart';
import 'package:noa/features/world/constants/map_motion_constants.dart';
import 'package:noa/features/world/models/map_presence_cluster.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_camera_zoom_provider.dart';
import 'package:noa/features/world/providers/map_exploration_center_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_pile_members_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/services/map_bearing_follower.dart';
import 'package:noa/features/world/services/map_presence_store.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_location_off_tap_provider.dart';
import 'package:noa/features/world/constants/map_post_bubble_constants.dart';
import 'package:noa/features/world/services/world_post_bubble_layer.dart';
import 'package:noa/features/world/services/world_region_layer.dart';
import 'package:noa/features/world/utils/map_compass_heading.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/home_settled_provider.dart';
import 'package:noa/features/world/providers/map_viewport_users_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/services/map_country_grid.dart';
import 'package:noa/features/world/services/world_map_gestures.dart';
import 'package:noa/features/world/services/map_ambient_cache_service.dart';
import 'package:noa/features/world/services/world_native_marker_controller.dart';
import 'package:noa/features/world/utils/world_native_geojson.dart';
import 'package:noa/features/world/utils/encounter_map_hide_rules.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/features/world/utils/map_cluster_avatar_rules.dart';
import 'package:noa/features/world/utils/map_cluster_pile_layout.dart';
import 'package:noa/features/world/utils/map_crowd_layout.dart';
import 'package:noa/features/world/utils/map_more_badge.dart';
import 'package:noa/features/world/utils/overlay_map_marker_gate.dart';
import 'package:noa/features/world/utils/world_marker_tap_policy.dart';
import 'package:noa/features/world/utils/world_pan_snap_target.dart';
import 'package:noa/features/world/widgets/map_location_off_prompt.dart';
import 'package:noa/features/world/widgets/map_credit_chip.dart';
import 'package:noa/features/world/widgets/map_offline_banner.dart';
import 'package:noa/features/world/widgets/map_pile_people_list.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/motion/motion_mode_provider.dart';
import 'package:noa/widgets/global/app_background.dart';

part 'world_page/world_page_camera_mixin.dart';
part 'world_page/world_page_gestures_mixin.dart';
part 'world_page/world_page_search_mixin.dart';
part 'world_page/world_page_state_mixin.dart';
part 'world_page/world_page_taps_mixin.dart';

// ---------------------------------------------------------------------------
// WorldPage
// ---------------------------------------------------------------------------
class WorldPage extends ConsumerStatefulWidget {
  const WorldPage({super.key});

  @override
  ConsumerState<WorldPage> createState() => _WorldPageState();
}

class _WorldPageState extends ConsumerState<WorldPage>
    with
        AutomaticKeepAliveClientMixin<WorldPage>,
        SingleTickerProviderStateMixin<WorldPage>,
        _WorldPageStateMixin,
        _WorldPageGesturesMixin,
        _WorldPageTapsMixin,
        _WorldPageCameraMixin,
        _WorldPageSearchMixin {
  /// Turns the Local camera to [_mapBearing] smoothly, frame by frame.
  /// Made on first turn, so dispose never creates a ticker.
  MapBearingFollower? _bearingFollowerOrNull;
  @override
  MapBearingFollower get _bearingFollower =>
      _bearingFollowerOrNull ??= MapBearingFollower(
        vsync: this,
        onFrame: _showBearingFrame,
        onSettled: (bearing) => _relayoutPinsAfterTurn(bearing, settled: true),
      );

  /// Locked at first paint so rebuilds (zoom/chrome) do not remount MapLibre.
  Geographic? _lockedInitCenter;
  double? _lockedInitZoom;

  /// Clears ambient tiles after a long MiniApp dwell (not mid-swipe).
  Timer? _miniAppAmbientClearTimer;
  static const _miniAppAmbientClearDwell = Duration(seconds: 5);

  /// Cover over the native surface until the style is up and the first
  /// tiles are drawn (fades to the map). It is the splash background, so a
  /// launch shows one picture from the splash to the drawn map.
  bool _mapStyleReady = false;
  bool _mapTilesDrawn = false;
  bool _mapSurfaceCoverVisible = true;

  /// Lifts the cover if no idle arrives (no network for tiles).
  Timer? _mapTilesDrawnFallback;
  static const _mapTilesDrawnMaxWait = Duration(seconds: 5);

  /// A beat after the cover lifts before Home counts as settled.
  Timer? _homeSettledTimer;
  static const _homeSettleBeat = Duration(seconds: 1);

  final WorldRegionLayer _regions = WorldRegionLayer();

  /// Waits for the camera to rest before asking for the posts in view.
  Timer? _postsAreaTimer;

  /// Skip presence-driven sync while MiniApp is settled.
  bool _freezeNativeMarkerUpdates = false;

  @override
  void initState() {
    super.initState();
    // A rebuild runs the marker sync again.
    _nativeMarkers.onRetryWanted = () {
      if (mounted && !_isDisposed) {
        setState(() {});
      }
    };
    // Post bubbles over Global faces follow them as soon as they move.
    _nativeMarkers.onFacesPublished = () {
      if (mounted && !_isDisposed) {
        _repaintBubblesIfAuthorsMoved();
      }
    };
    // Countries for the Global crowd (nobody steps into the sea or the next
    // country), read once in the background; until then the crowd is laid
    // out without them, then again.
    if (MapCountryGrid.current == null) {
      unawaited(
        MapCountryGrid.load().then((grid) {
          if (grid != null && mounted && !_isDisposed) {
            _nativeMarkers.invalidateSyncKey();
            setState(() {});
          }
        }),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final c = ref.read(pageControllerProvider);
      c.addListener(_onTabPageForMarkers);
      _onTabPageForMarkers();
    });
  }

  void _onTabPageForMarkers() {
    if (!mounted) {
      return;
    }
    // Avoid setState / .page reads while layout is still running.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _onTabPageForMarkers();
        }
      });
      return;
    }
    final page = HeaderBrandConstants.pageValue(
      ref.read(pageControllerProvider),
    );
    // Pause motion sensors once Home map is no longer the primary surface
    // (MiniApp swipe / offstage). Global zoom is gated separately.
    final surfaceActive = HeaderBrandConstants.sharedMapOpacity(page) > 0.5;
    ref.read(mapHomeSurfaceActiveProvider.notifier).setActive(surfaceActive);

    // Only clear when Lab is nearly settled — mid-drag clear wiped NPCs.
    final hide = page >= 0.92;
    if (hide == _hideMapMarkersForMiniApp) {
      return;
    }
    if (kDebugMode) {
      _log.info(
        '[MAP_MARKERS] MiniApp hide=$hide page=${page.toStringAsFixed(2)}',
      );
    }
    setState(() {
      _hideMapMarkersForMiniApp = hide;
      _freezeNativeMarkerUpdates = hide;
    });
    if (hide) {
      unawaited(_nativeMarkers.clearMarkers());
      unawaited(
        _postBubbles.update(
          ref.read(postMapBubblesProvider),
          liftPx: _postBubbleLift(),
          hidden: true,
        ),
      );
      _scheduleMiniAppAmbientClear();
    } else {
      _cancelMiniAppAmbientClear();
      _paintPostBubbles();
      // Back to Home: force full pin republish after Lab clear.
      _nativeMarkers.invalidateSyncKey();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isDisposed) {
          setState(() {});
        }
      });
    }
  }

  void _scheduleMiniAppAmbientClear() {
    _cancelMiniAppAmbientClear();
    _miniAppAmbientClearTimer = Timer(_miniAppAmbientClearDwell, () {
      if (_isDisposed || !_hideMapMarkersForMiniApp) {
        return;
      }
      unawaited(MapAmbientCacheService.clearAmbientCache());
    });
  }

  void _cancelMiniAppAmbientClear() {
    _miniAppAmbientClearTimer?.cancel();
    _miniAppAmbientClearTimer = null;
  }

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final friendsAsync = ref.watch(mapViewportUsersProvider);
    final friends = friendsAsync.maybeWhen(
      data: (list) => list,
      orElse: () => const <FriendLocation>[],
    );

    // Live zoom for camera / presence bucket. Markers stay at GPS — no shell
    // hard-pin ring. Chrome is UI-only (bubble + FABs).
    final zoomLevel = ref.watch(mapZoomLevelNotifierProvider);
    // Keep compass provider alive WITHOUT rebuilding WorldPage on every
    // heading tick — rebuilds cancel in-flight native marker sync (NPCs vanish
    // on Local until Global→Local / compass off). Bearing uses ref.listen below.
    ref.watch(mapLocalCompassProvider.select((_) => 0));
    final mapMarkerFriends = friends;

    final selectedFriendId = ref.watch(
      mapMarkerUiProvider.select((s) => s.selectedUserId),
    );
    final selectedHint = ref.watch(
      mapMarkerUiProvider.select((s) => s.selectedHint),
    );

    // Posts & Chat: repaint bubbles when the posts or the zoom level change.
    ref.listen(postMapBubblesProvider, (_, _) => _paintPostBubbles());
    ref.listen(appOverlayManagerProvider, (_, _) => _paintPostBubbles());
    ref.listen(
      challengeWizardProvider.select((w) => w.isActive),
      (_, _) => _paintPostBubbles(),
    );
    ref.listen(mapZoomLevelNotifierProvider, (_, _) {
      _paintPostBubbles();
      _schedulePostsArea();
    });

    // Location off removes the MapLibre view (see build). Its controller,
    // style and self pin die with it — without this the hero avatar stays
    // hidden behind a self pin nobody draws any more.
    ref.listen<bool>(locationGateProvider.select((g) => g.isOff), (prev, off) {
      if (!off || prev == true || _isDisposed) {
        return;
      }
      _controller = null;
      _nativeMarkers.detachStyle();
      _postBubbles.detachStyle();
      ref.read(nativeSelfPinPaintedProvider.notifier).setPainted(false);
      ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(false);
      _mapTilesDrawnFallback?.cancel();
      setState(() {
        _mapStyleReady = false;
        _mapTilesDrawn = false;
        _mapSurfaceCoverVisible = true;
      });
    });

    // Home entered / returned to (even already on Local): back on the player.
    // Post-frame: the bump can come from a notifier mid-build, and a rung
    // change in the same call starts its own sync first.
    ref.listen<int>(mapHomeRecenterTickProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _recenterLocalIfIdle(reason: 'home entered');
      });
    });

    // Friend profile lives in shell OverlayPortal; clean map search pin when closed.
    ref.listen(mapMarkerUiProvider.select((s) => s.openProfile), (prev, next) {
      if (prev == null || next != null) {
        return;
      }
      final recenter = _cameraFollowedSearch;
      ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(false);
      _nativeMarkers.invalidateSyncKey();
      final me = ref.read(userIdProvider)?.trim() ?? '';
      if (me.isNotEmpty) {
        unawaited(_nativeMarkers.stripSelfPin(me));
      }
      setState(() {
        _searchPin = null;
        _clusterInjectUser = null;
        _clusterInjectCellId = null;
        _cameraFollowedSearch = false;
      });
      if (recenter) {
        _releaseCameraFocus();
      }
    });

    // Smooth camera on discrete zoom rung (one step per pinch gesture).
    ref.listen<MapZoomLevel>(mapZoomLevelNotifierProvider, (prev, next) {
      if (prev == next) {
        return;
      }
      // Republish for the new rung. Keep painted if self still in last specs
      // so PersistentAvatar does not flash at 240px while natives rebuild.
      _nativeMarkers.invalidateSyncKey();
      _cancelWorldPan();
      ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(false);
      final selfId = ref.read(userIdProvider)?.trim() ?? '';
      final stillHasSelf =
          selfId.isNotEmpty && _nativeMarkers.selfSpec(selfId) != null;
      if (!stillHasSelf) {
        ref.read(nativeSelfPinPaintedProvider.notifier).setPainted(false);
      }
      unawaited(
        _syncCameraToUser(
          instant: false,
          nativeDuration: const Duration(milliseconds: 320),
        ),
      );
    });

    // Keep user centered on live location updates (unless motion freezes map).
    // Local only — Global exploration should not auto-recenter on walking GPS.
    // Search fly-to: camera on friend; self stays as a GPS map pin.
    ref.listen(mapUserLocationNotifierProvider, (_, next) {
      final pos = next.value;
      if (pos == null) {
        return;
      }
      if (ref.read(mapZoomLevelNotifierProvider) == MapZoomLevel.global) {
        return;
      }
      // Prefer the compass; GPS course only while moving (course is junk at rest).
      var bearingChanged = false;
      if (ref.read(mapLocalCompassProvider) == null &&
          pos.speed >= MapMotionConstants.gpsCourseMinSpeedMps) {
        bearingChanged = _applyHeading(
          pos.heading,
          headingAccuracy: pos.headingAccuracy,
        );
      }
      if (_cameraFollowedSearch) {
        // A fly-to whose focus is gone (selection dropped without
        // [_clearSearchHighlight]) left the camera parked while the self pin
        // walked off-screen under the centred story callout. Resume follow.
        final selected = ref.read(mapMarkerUiProvider).selectedUserId != null;
        if (ref.read(mapPinSelfOnMapProvider) || selected) {
          return;
        }
        _log.info(
          '[MAP_CENTER] stale fly-to flag with no focus — resuming follow',
        );
        _cameraFollowedSearch = false;
      }
      if (ref.read(motionFreezesMapProvider) && !_selfOutOfViewWhileFrozen()) {
        return;
      }
      final nextCenter = Geographic(lat: pos.latitude, lon: pos.longitude);
      _initialCenter = nextCenter;
      // A rung animation or live pinch owns the camera; replay this fix once
      // it settles (a stationary player may never get another one).
      if (_cameraLevelSyncInFlight || _pinchPreviewActive) {
        _recenterAfterSync = true;
        return;
      }
      final last = _lastSyncedUserCenter;
      final moved =
          last == null ||
          !_syncedToLiveFix ||
          Geolocator.distanceBetween(
                last.lat,
                last.lon,
                nextCenter.lat,
                nextCenter.lon,
              ) >=
              MapMotionConstants.cameraRecenterMeters;
      if (moved) {
        unawaited(_syncCameraToUser());
      } else if (bearingChanged) {
        unawaited(_applyLocalBearingCamera());
      }
    });

    // Local standing-still compass (OS-fused heading, pre-stabilised).
    ref.listen<double?>(mapLocalCompassProvider, (_, heading) {
      if (heading == null) {
        return;
      }
      if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.local) {
        return;
      }
      if (!_setCompassBearing(heading) || _cameraFollowedSearch) {
        return;
      }
      if (ref.read(motionFreezesMapProvider)) {
        return;
      }
      unawaited(_applyLocalBearingCamera());
    });

    // Live-sync open profile when viewport users update (no fly-to).
    ref.listen<AsyncValue<List<FriendLocation>>>(mapViewportUsersProvider, (
      _,
      next,
    ) {
      next.whenData((list) {
        final openProfile = ref.read(mapMarkerUiProvider).openProfile;
        if (openProfile != null) {
          final liveData = list
              .where((f) => f.userId == openProfile.userId)
              .firstOrNull;
          if (liveData != null) {
            final fromMap = FriendProfileData.fromFriendLocation(liveData);
            final merged = openProfile.copyWith(
              relationship: fromMap.relationship,
              name: fromMap.name,
              avatarUrl: fromMap.avatarUrl,
              isGenesisCompleted: fromMap.isGenesisCompleted,
              genesisOnboardingStep: fromMap.genesisOnboardingStep,
              incomingChallengeId: fromMap.incomingChallengeId,
              incomingChallengeText: fromMap.incomingChallengeText,
              clearIncomingChallenge: fromMap.incomingChallengeId == null,
              friendRequestId: fromMap.friendRequestId,
              clearFriendRequestId: fromMap.friendRequestId == null,
              npc: openProfile.isNpc ? liveData : null,
            );
            final npcChanged =
                openProfile.isNpc &&
                npcCardFieldsChanged(openProfile.npc!, liveData);
            if (npcChanged ||
                merged.relationship != openProfile.relationship ||
                merged.incomingChallengeId != openProfile.incomingChallengeId ||
                merged.friendRequestId != openProfile.friendRequestId ||
                merged.isGenesisCompleted != openProfile.isGenesisCompleted ||
                merged.genesisOnboardingStep !=
                    openProfile.genesisOnboardingStep) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  ref
                      .read(mapMarkerUiProvider.notifier)
                      .mergeOpenProfile(merged);
                }
              });
            }
          }
        }
      });
    });

    // Typeahead navigate — open profile only, no camera fly.
    ref.listen<MapNavPoint?>(mapNavigateProvider, (_, point) {
      if (point == null) {
        return;
      }
      ref.read(mapNavigateProvider.notifier).consume();

      final npcPin = point.npcPin;
      if (npcPin != null) {
        _showPinOnLocal(
          FriendLocation(
            userId: npcPin.npcId,
            name: npcPin.name,
            avatar: npcPin.imageUrl,
            latitude: point.lat,
            longitude: point.lng,
            isActive: true,
            isNpc: true,
            isUserCreatedNpc: true,
          ),
        );
        return;
      }

      FriendLocation? match;
      if (point.userId != null && point.userId!.isNotEmpty) {
        match = friends.where((f) => f.userId == point.userId).firstOrNull;
      }
      // Nearest-pin fallback never picks the player: a point a few metres
      // from them (a connection's NPC) would select their own avatar.
      final selfId = ref.read(userIdProvider)?.trim() ?? '';
      match ??= friends
          .where(
            (f) =>
                f.userId != selfId &&
                (f.latitude - point.lat).abs() < 0.001 &&
                (f.longitude - point.lng).abs() < 0.001,
          )
          .firstOrNull;

      if (match != null) {
        ref.read(mapMarkerUiProvider.notifier)
          ..recordTapDown(Alignment.center)
          ..selectUser(match.userId);
        ref.read(mapPinSelfOnMapProvider.notifier).setEnabled(false);
        setState(() {
          _searchPin = null;
          _clusterInjectUser = null;
          _clusterInjectCellId = null;
          _cameraFollowedSearch = false;
        });
      } else if (point.userId != null && point.userId!.isNotEmpty) {
        // Prefer cluster inject over ghost pin when a presence cluster is near.
        final stub = FriendSearchUser(
          userId: point.userId!,
          username: point.userId!,
          name: point.name ?? 'Friend',
          avatar: point.avatarUrl,
          latitude: point.lat,
          longitude: point.lng,
        );
        _highlightFromSearch(stub, friends);
      } else {
        ref.read(mapMarkerUiProvider.notifier).clearHighlight();
        setState(() {
          _searchPin = FriendLocation(
            userId: point.userId ?? 'search-pin',
            name: point.name ?? 'Friend',
            avatar: point.avatarUrl,
            latitude: point.lat,
            longitude: point.lng,
            isActive: true,
          );
          _clusterInjectUser = null;
          _clusterInjectCellId = null;
          _cameraFollowedSearch = true;
        });
        unawaited(_focusOnFriend(lat: point.lat, lng: point.lng));
      }
    });

    // Typeahead row select — open profile only, no camera fly.
    ref.listen<FriendSearchUser?>(mapProfileTapProvider, (_, user) {
      if (user == null) {
        return;
      }
      ref.read(mapProfileTapProvider.notifier).consume();
      _highlightFromSearch(user, friends);
    });

    // A row of the Local circle's "+N" list: open their card as a tap on
    // them would (an NPC's card, a player's profile), at their real spot —
    // also if they left the circle while the list was open.
    ref.listen<FriendSearchUser?>(mapLocalPileTapProvider, (_, user) {
      if (user == null) {
        return;
      }
      ref.read(mapLocalPileTapProvider.notifier).consume();
      final person =
          _nativeMarkers.localNear(user.userId) ??
          friendLocationFromSearchUser(user);
      if (WorldMarkerTapPolicy.npcStartsEncounterOnFirstTap(
        person,
        ref.read(mapZoomLevelNotifierProvider),
      )) {
        _handleMarkerFirstTap(person);
      } else {
        _handleMarkerSecondTap(person);
      }
    });

    final presenceBucket = ref.watch(
      mapPresenceProvider.select((s) => s.visibleBucket),
    );
    // Marker taps off while a blocking flow (encounter/genesis/wizard) runs.
    final interactionLocked = ref.watch(shellInteractionLockProvider);
    // Challenge prompt draws the challenged player itself (like encounters).
    final challengeActive = ref.watch(
      challengeWizardProvider.select((w) => w.isActive),
    );
    // Any interactive overlay: publish self only (no NPCs / users / clusters).
    final overlayActive =
        ref.watch(appOverlayManagerProvider) || challengeActive;
    // Game encounters draw both avatars — hide the map self pin too. The
    // hatch + naming hero owns self as well: without this the marker sync
    // re-inserted the last painted self pin (same zoom rung) next to the
    // hero — two copies of the new avatar while naming.
    final hideSelf =
        ref.watch(heroOwnsSelfDuringHatchProvider) ||
        challengeActive ||
        (overlayActive &&
            OverlayMapMarkerGate.hideSelfFor(
              ref.watch(activeOverlayKindProvider),
              talkHasPortrait: ref.watch(npcTalkHasPortraitProvider),
            ));
    // Encounter overlays and the challenge prompt both hide the map; it comes
    // back when the last of them closes. The prompt is not an
    // [appOverlayManagerProvider] overlay, so closing it used to leave the
    // camera on the challenged player and the callout over our face.
    ref.listen<bool>(appOverlayManagerProvider, (prev, next) {
      if (prev == true &&
          !next &&
          !ref.read(challengeWizardProvider).isActive) {
        _onMapOverlayClosed();
      }
    });
    ref.listen<bool>(challengeWizardProvider.select((w) => w.isActive), (
      prev,
      next,
    ) {
      if (prev == true && !next && !ref.read(appOverlayManagerProvider)) {
        _onMapOverlayClosed();
      }
    });

    // Tapping another player centres on them; closing their profile brings the
    // camera back to our own avatar instead of leaving it parked on theirs.
    ref.listen<bool>(mapMarkerUiProvider.select((s) => s.openProfile != null), (
      prev,
      next,
    ) {
      if (prev != true || next || !mounted || _isDisposed) {
        return;
      }
      _clearSearchHighlight(recenterIfNeeded: true);
    });
    final hideKeys = ref.watch(encounterMapHiddenKeysProvider);
    ref.listen<Set<String>>(encounterMapHiddenKeysProvider, (prev, next) {
      if (next.isEmpty) {
        return;
      }
      final ui = ref.read(mapMarkerUiProvider);
      final selected = ui.selectedUserId;
      final open = ui.openProfile;
      final hideSelected =
          selected != null &&
          EncounterMapHideRules.matchesUser(keys: next, userId: selected);
      final hideOpen =
          open != null &&
          EncounterMapHideRules.matchesUser(
            keys: next,
            userId: open.userId,
            name: open.name,
          );
      if (hideSelected || hideOpen) {
        ref.read(mapMarkerUiProvider.notifier).clearHighlight();
      }
    });
    // Rebuild when relationships change so native pins refresh chrome/status.
    ref.watch(friendRelationshipOverridesProvider);
    final rawClusters =
        zoomLevel == MapZoomLevel.global &&
            presenceBucket == MapPresenceBucket.global
        ? ref.watch(mapPresenceProvider.select((s) => s.clusters))
        : const <MapPresenceCluster>[];
    final clusters = overlayActive
        ? const <MapPresenceCluster>[]
        : EncounterMapHideRules.filterClusters(rawClusters, hideKeys);
    // Keep self + open-profile user pinned (hiding the latter cleared Global).
    final selfUserId = ref.read(userIdProvider)?.trim() ?? '';
    final friendsForMarkers = OverlayMapMarkerGate.friendsForMarkers(
      friends: mapMarkerFriends,
      selfUserId: selfUserId,
      overlayActive: overlayActive,
      hideSelf: hideSelf,
    );
    final growthHudOpen = ref.watch(growthHudOpenProvider);
    // Who has a live post: their faces lead Global piles. Watched as a key,
    // so the bubbles' minute tick does not rebuild the map.
    ref.watch(
      postAuthorIdsOnMapProvider.select(
        (ids) => (ids.toList()..sort()).join(','),
      ),
    );
    final posterIds = ref.read(postAuthorIdsOnMapProvider);
    // The player's own NPCs never show a `!` (no encounter with your own).
    // Game features off: no NPC pins, so no need to fetch them.
    final gameOn = ref.watch(appStateManagerProvider.select((s) => s.gameMode));
    final ownNpcIds = <String>{
      if (gameOn)
        for (final n in ref.watch(myPlayerNpcsProvider).value ?? const [])
          if (n.npcId.isNotEmpty) n.npcId,
    };
    // Pins render via SymbolLayer only.

    if (!_freezeNativeMarkerUpdates && !_hideMapMarkersForMiniApp) {
      final syncFriends = friendsForMarkers;
      final syncClusters = clusters;
      final syncLevel = zoomLevel;
      final syncSelected = selectedFriendId;
      final syncSelectedHint = selectedHint;
      final syncSelf = selfUserId;
      final syncPin = overlayActive ? null : _searchPin;
      final syncInject = overlayActive ? null : _clusterInjectUser;
      final syncInjectCell = overlayActive ? null : _clusterInjectCellId;
      final syncZoom = _syncZoomFor(syncLevel);
      _pinsLaidOutAtBearing = _bearingForLevel(syncLevel);
      final syncNudgeIds = <String>{
        for (final e in ref.read(friendChallengeOverridesProvider).entries)
          if ((e.value ?? '').trim().isNotEmpty) e.key,
      };
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _isDisposed || _freezeNativeMarkerUpdates) {
          return;
        }
        unawaited(() async {
          final pinSelfOnMap = ref.read(mapPinSelfOnMapProvider);
          // Native self only after hatch bytes are allowed — otherwise Local
          // paints a second embryo next to the Flutter hero.
          final shouldOwnNativeSelf = ref.read(
            exposeHatchedAvatarBytesProvider,
          );
          void markSelfPainted() {
            if (!mounted || _isDisposed || !shouldOwnNativeSelf) {
              return;
            }
            if (!_nativeMarkers.isSelfPinPainted(syncSelf)) {
              return;
            }
            ref.read(nativeSelfPinPaintedProvider.notifier).setPainted(true);
          }

          final viewer =
              ref.read(mapUserLocationNotifierProvider).value ??
              ref.read(mapUserLocationNotifierProvider.notifier).lastWalkFix;
          await _nativeMarkers.sync(
            friends: syncFriends,
            clusters: syncClusters,
            level: syncLevel,
            selfUserId: syncSelf,
            selectedId: syncSelected,
            selectedHint: syncSelectedHint,
            searchPin: syncPin,
            clusterInjectUser: syncInject,
            clusterInjectCellId: syncInjectCell,
            pinSelfOnMap: pinSelfOnMap,
            allowEmpty: overlayActive,
            hideSelf: hideSelf,
            onSelfPublished: markSelfPainted,
            viewerLat: viewer?.latitude,
            viewerLng: viewer?.longitude,
            cameraBearingDeg: _bearingForLevel(syncLevel),
            cameraZoom: syncZoom,
            nudgeUserIds: syncNudgeIds,
            ownNpcIds: ownNpcIds,
            // Only Global piles faces; Local never repaints for a post.
            posterIds: syncLevel == MapZoomLevel.global
                ? posterIds
                : const <String>{},
            waterAt: syncLevel == MapZoomLevel.global && _controller != null
                ? () => WorldNativeMarkerCrowd.drawnWater(
                    _controller!,
                    _mapKey.currentContext?.size ?? Size.zero,
                  )
                : null,
          );
          if (!mounted || _isDisposed) {
            return;
          }
          // Final settle (search pin off / self stripped / sync early-return).
          ref
              .read(nativeSelfPinPaintedProvider.notifier)
              .setPainted(
                shouldOwnNativeSelf &&
                    _nativeMarkers.isSelfPinPainted(syncSelf),
              );
          _repaintBubblesIfAuthorsMoved();
        }());
      });
    }

    // "Open Attributes" after the hatch: the map draws "me", so the coach
    // spotlights a box over the native self pin (hero layer is hidden).
    final selfPinRect =
        ref.watch(
              postTabWalkthroughProvider.select(
                (w) => w.flow == PostTabInviteFlow.attributesAwaitHome,
              ),
            ) &&
            !ref.watch(heroAvatarLayerVisibleProvider)
        ? _measureSelfPin()
        : null;

    // Location off: plain surface + [MapLocationOffPrompt], no map.
    final locationOff = ref.watch(locationGateProvider.select((g) => g.isOff));

    // SizedBox.expand — not Scaffold. As a shell overlay, Scaffold/loose Stack
    // can resolve to 0x0 and MapLibre never creates a platform view.
    return SizedBox.expand(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── Full-bleed locked map ────────────────────────────────────
          KeyedSubtree(
            key: ref.read(coachMarkKeysProvider).worldMapKey,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final mapW = constraints.maxWidth;
                final mapH = constraints.maxHeight;
                final shortest = math.min(mapW, mapH);
                if (shortest > 0 && (shortest - _mapSizePx).abs() > 1) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) {
                      return;
                    }
                    final prev = _mapSizePx;
                    _mapSizePx = shortest;
                    if (prev <= 0 || (prev - shortest).abs() > 8) {
                      unawaited(_syncCameraToUser());
                    }
                  });
                }

                final gestureLayer = IgnorePointer(
                  ignoring: interactionLocked || growthHudOpen,
                  child: Listener(
                    key: _gestureListenerKey,
                    onPointerDown: _onMapPointerDown,
                    onPointerMove: _gestures.onPointerMove,
                    onPointerUp: _onMapPointerUp,
                    onPointerCancel: _onMapPointerCancel,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onScaleStart: _gestures.onScaleStart,
                      onScaleUpdate: _gestures.onScaleUpdate,
                      onScaleEnd: _gestures.onScaleEnd,
                      child: const SizedBox.expand(),
                    ),
                  ),
                );

                // Location off: no map, but the swipe to other tabs stays.
                // The retro sky (same as Lab) instead of a flat navy fill.
                if (locationOff) {
                  // No map to wait for: Home is settled once it shows.
                  SchedulerBinding.instance.addPostFrameCallback(
                    (_) => _scheduleHomeSettled(),
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [const AppBackground(), gestureLayer],
                  );
                }

                // Never create AndroidView / UiKitView at 0x0.
                if (mapW < 1 || mapH < 1) {
                  return const AppBackground();
                }

                // Hold cover until a real GPS / persisted center exists —
                // never lock MapLibre to a hardcoded country default.
                final seedCenter =
                    _initialCenter ??
                    (() {
                      final pos =
                          ref.read(mapUserLocationNotifierProvider).value ??
                          ref
                              .read(mapUserLocationNotifierProvider.notifier)
                              .lastWalkFix;
                      if (pos == null) {
                        return null;
                      }
                      return Geographic(lat: pos.latitude, lon: pos.longitude);
                    })();
                if (seedCenter == null) {
                  return const AppBackground();
                }
                _initialCenter ??= seedCenter;
                _lockedInitCenter ??= seedCenter;
                _lockedInitZoom ??= _zoomForLevel(
                  zoomLevel,
                  _lockedInitCenter!.lat,
                );

                // IgnorePointer on MapLibre: native Android ScaleGestureDetector
                // must not see multitouch (splits view trees and blocks
                // World→Local). Flutter ScaleGestureDetector owns pinch/swipe/tap;
                // marker hits use toLngLat + proximity.
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    IgnorePointer(
                      child: MapLibreMap(
                        key: _mapKey,
                        options: _stableMapOptions(
                          initCenter: _lockedInitCenter!,
                          initZoom: _lockedInitZoom!,
                        ),
                        onCameraMoveStart: (_) => _onMapCameraEvent(),
                        onCameraMove: _onMapCameraMove,
                        onCameraMoveEnd: _onMapCameraMoveEnd,
                        onIdle: (_) => _onMapIdle(),
                        onClick: _onMapClick,
                        onMapCreated: _onMapCreated,
                        onStyleLoaded: _onStyleLoaded,
                        // Pins via SymbolLayer only.
                        children: const [],
                      ),
                    ),
                    if (selfPinRect != null)
                      Positioned.fromRect(
                        rect: selfPinRect,
                        child: IgnorePointer(
                          child: SizedBox(
                            key: ref
                                .read(coachMarkKeysProvider)
                                .selfPinSpotlightKey,
                          ),
                        ),
                      ),
                    IgnorePointer(
                      child: Center(
                        child: SizedBox(
                          key: ref
                              .read(coachMarkKeysProvider)
                              .worldMapSpotlightKey,
                          // Wide enough to show map around the avatar — a
                          // 42% square only framed the avatar ("Local map"
                          // showed no map).
                          width: (mapW - 32).clamp(160.0, 560.0),
                          height: (mapH * 0.45).clamp(200.0, 420.0),
                        ),
                      ),
                    ),
                    if (_mapSurfaceCoverVisible)
                      IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: _mapStyleReady && _mapTilesDrawn ? 0.0 : 1.0,
                          duration: const Duration(milliseconds: 320),
                          curve: Curves.easeOut,
                          onEnd: _onMapCoverFadeEnd,
                          child: const AppBackground(),
                        ),
                      ),
                    gestureLayer,
                  ],
                );
              },
            ),
          ),

          // Tab swipe / pinch / tap: Flutter GestureDetector above IgnorePointer map.

          // ── Location off: ask to turn it on (the map stays plain) ──
          const MapLocationOffPrompt(),

          // ── Offline pill: realtime down for a while, cache is all we have ──
          const MapOfflineBanner(),

          // ── Everyone in a Global pile, after a tap on its "+N" circle ──
          const MapPilePeopleList(),

          // ── Map data credit (OpenStreetMap / OpenMapTiles) ──
          const MapCreditChip(),
        ],
      ),
    );
  }

  @override
  bool get wantKeepAlive => true;

  void _onMapCreated(MapController controller) {
    if (!mounted) {
      return;
    }
    _controller = controller;
    _log.info('MapLibre map created');
    unawaited(_syncCameraToUser());
    // Fallback if onStyleLoaded is delayed/missing on some devices.
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      _markMapStyleReady();
    });
    _mapTilesDrawnFallback?.cancel();
    _mapTilesDrawnFallback = Timer(_mapTilesDrawnMaxWait, _markMapTilesDrawn);
  }

  /// Native idle: everything in view is drawn. The first one after the
  /// style is up lifts the load cover.
  void _onMapIdle() {
    _onMapCameraEvent();
    if (_mapStyleReady) {
      _markMapTilesDrawn();
    }
  }

  void _markMapTilesDrawn() {
    _mapTilesDrawnFallback?.cancel();
    if (!mounted || _isDisposed || _mapTilesDrawn) {
      return;
    }
    setState(() {
      _mapTilesDrawn = true;
    });
  }

  /// Home counts as settled a beat after its map shows.
  void _scheduleHomeSettled() {
    if (_homeSettledTimer != null || _isDisposed) {
      return;
    }
    _homeSettledTimer = Timer(_homeSettleBeat, () {
      if (_isDisposed) {
        return;
      }
      ref.read(homeSettledProvider.notifier).markSettled();
    });
  }

  /// Bubbles sit just above an avatar's head: the face size at this zoom.
  double _postBubbleLift() {
    final level = ref.read(mapZoomLevelNotifierProvider);
    return level == MapZoomLevel.global
        ? WorldMarkerMetrics.worldMarkerBase +
              MapPostBubbleConstants.liftGapGlobal
        : WorldMarkerMetrics.localMarkerBase +
              MapPostBubbleConstants.liftGapLocal;
  }

  /// Bubbles on the map, or none while an overlay (a thread, an NPC, a
  /// match) or the Lab owns the screen: they would show through it.
  void _paintPostBubbles() {
    if (_isDisposed) {
      return;
    }
    final hidden =
        _hideMapMarkersForMiniApp ||
        ref.read(appOverlayManagerProvider) ||
        ref.read(challengeWizardProvider).isActive;
    // Local zoom: the player's own post is in the callout over their avatar
    // (the big home avatar would cover a map bubble). Global keeps it.
    final local = ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global;
    final bubbles = [
      for (final b in ref.read(postMapBubblesProvider))
        if (!(local && b.isMine)) local ? b : _overAuthor(b),
    ];
    _bubbleSpotsKey = _spotsKey(bubbles);
    // Over its author's face as drawn: beside their point, at its size.
    final shiftById = <String, (double, double)>{
      if (!local)
        for (final b in bubbles)
          if (_nativeMarkers.crowdHeadOf(b.authorUserId) case final h?)
            b.postId: (h.dx, h.lift + MapPostBubbleConstants.liftGapGlobal),
    };
    unawaited(
      _postBubbles.update(
        bubbles,
        liftPx: _postBubbleLift(),
        shiftByPostId: shiftById,
        hidden: hidden,
      ),
    );
  }

  /// Global: a post's bubble stands over its author's face as drawn (their
  /// real spot), not the post's map cell. Not drawn: where the post says.
  PostMapBubble _overAuthor(PostMapBubble b) {
    final head = _nativeMarkers.crowdHeadOf(b.authorUserId);
    return head == null ? b : b.at(head.lat, head.lng);
  }

  /// Where the painted bubbles stand (and how high), so a marker sync
  /// repaints them only when an author's face appeared, went, moved or
  /// changed size.
  String _bubbleSpotsKey = '';

  String _spotsKey(List<PostMapBubble> bubbles) => [
    for (final b in bubbles)
      if (_nativeMarkers.crowdHeadOf(b.authorUserId) case final h?)
        '${b.postId}@${b.lat},${b.lng}^${h.dx},${h.lift}'
      else
        '${b.postId}@${b.lat},${b.lng}',
  ].join('|');

  /// After a marker sync on Global: bubbles follow their authors' faces.
  void _repaintBubblesIfAuthorsMoved() {
    if (ref.read(mapZoomLevelNotifierProvider) != MapZoomLevel.global) {
      return;
    }
    final spots = _spotsKey([
      for (final b in ref.read(postMapBubblesProvider)) _overAuthor(b),
    ]);
    if (spots != _bubbleSpotsKey) {
      _paintPostBubbles();
    }
  }

  /// Asks for the posts in view once the camera has rested a moment.
  @override
  void _schedulePostsArea() {
    _postsAreaTimer?.cancel();
    _postsAreaTimer = Timer(MapPostBubbleConstants.areaDebounce, () {
      final controller = _controller;
      if (controller == null || _isDisposed || !_mapStyleReady) {
        return;
      }
      try {
        final region = controller.getVisibleBounds();
        unawaited(
          ref
              .read(postMapActionsProvider)
              .loadArea(
                south: region.south,
                west: region.west,
                north: region.north,
                east: region.east,
              ),
        );
      } catch (e) {
        _log.fine('[POSTS] visible region unavailable: $e');
      }
    });
  }

  Future<void> _onStyleLoaded(StyleController style) async {
    _log.info('MapLibre style loaded');
    await _nativeMarkers.attachStyle(style);
    // After the pins (layers stack above them); the map does not wait.
    unawaited(_postBubbles.attachStyle(style));
    unawaited(_regions.attachStyle(style));
    _schedulePostsArea();
    if (mounted && !_isDisposed) {
      // Style images are gone until the next sync re-adds them — show the
      // hero avatar meanwhile instead of a blank native self pin.
      ref.read(nativeSelfPinPaintedProvider.notifier).setPainted(false);
    }
    _markMapStyleReady();
    if (mounted && !_isDisposed) {
      setState(() {});
      // The fly sent from onMapCreated (before style + frame size) can be
      // dropped, leaving the avatar wherever the seed camera landed. Re-sync
      // now that the style is up, unless the player already owns the camera.
      if (!_pinchPreviewActive &&
          !_worldCameraPanned &&
          !_cameraFollowedSearch) {
        unawaited(_syncCameraToUser(instant: true));
      } else {
        unawaited(_assertLevelPitch());
      }
    }
  }

  void _markMapStyleReady() {
    if (!mounted || _mapStyleReady) {
      return;
    }
    setState(() {
      _mapStyleReady = true;
    });
  }

  void _onMapCoverFadeEnd() {
    if (!mounted ||
        !_mapStyleReady ||
        !_mapTilesDrawn ||
        !_mapSurfaceCoverVisible) {
      return;
    }
    setState(() {
      _mapSurfaceCoverVisible = false;
    });
    _scheduleHomeSettled();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _bearingFollowerOrNull?.dispose();
    _stopWorldFling();
    _postsAreaTimer?.cancel();
    _mapTilesDrawnFallback?.cancel();
    _homeSettledTimer?.cancel();
    _panSettleTimer?.cancel();
    _cancelIdleRecenter();
    _cancelMiniAppAmbientClear();
    // Do not clear ambient here — dispose also runs on accidental remount and
    // forces a cold tile refill. Dwell timer covers long MiniApp stays.
    try {
      ref.read(mapHomeSurfaceActiveProvider.notifier).setActive(false);
      ref.read(pageControllerProvider).removeListener(_onTabPageForMarkers);
    } catch (_) {}
    _nativeMarkers.dispose();
    _controller = null;
    super.dispose();
  }
}
