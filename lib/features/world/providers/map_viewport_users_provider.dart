import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/providers/hatched_avatar_gate_profile.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/global_self_pin_latch_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/utils/encounter_map_hide_rules.dart';
import 'package:noa/features/world/utils/world_marker_metrics.dart';
import 'package:noa/models/friend_search_user.dart';

/// Keys for the opponent currently in a match — hide their map / Home pin.
final encounterMapHiddenKeysProvider = Provider<Set<String>>((ref) {
  final slice = ref.watch(
    encounterControllerProvider.select(
      (s) => (
        active: s.status != EncounterStatus.idle,
        pvpOpponentId: s.pvpOpponentId,
        pveProfileSlug: s.pveProfileSlug,
        opponentName: s.data?.opponent.name,
      ),
    ),
  );
  if (!slice.active) {
    return const <String>{};
  }
  return EncounterMapHideRules.keysFrom(
    pvpOpponentId: slice.pvpOpponentId,
    pveProfileSlug: slice.pveProfileSlug,
    opponentName: slice.opponentName,
  );
});

/// Live self coordinates as a value-equal record (null until the first fix).
final _selfFixProvider = Provider<(double, double)?>((ref) {
  return ref.watch(
    mapUserLocationNotifierProvider.select((s) {
      final p = s.value;
      return p == null ? null : (p.latitude, p.longitude);
    }),
  );
});

/// Solo map markers from the visible WS presence bucket (+ always self).
///
/// Local + Global both paint self as a native foot-anchored SymbolLayer pin
/// (PersistentAvatar is hidden once painted). Local uses live GPS so feet stay
/// under the camera; Global latches so walking does not move the world pin.
final mapViewportUsersProvider = Provider<AsyncValue<List<FriendLocation>>>((
  ref,
) {
  final presence = ref.watch(
    mapPresenceProvider.select(
      (s) =>
          (s.revision, s.loading, s.visibleBucket, s.users, s.clusters.length),
    ),
  );

  final currentUserId = ref.watch(userIdProvider);
  final overrides = ref.watch(friendRelationshipOverridesProvider);
  final challengeOverrides = ref.watch(friendChallengeOverridesProvider);
  final profile = ref.watch(hatchedGateProfileProvider);
  final displayName = ref.watch(currentUserDisplayNameProvider);
  final avatarUrl = ref.watch(currentUserAvatarUrlProvider);

  // Game features off: no NPC pins and no PvP nudge on friends.
  final gameOn = ref.watch(appStateManagerProvider.select((s) => s.gameMode));
  final pvpRelations = gameOn
      ? ref.watch(pvpRelationsProvider)
      : const <String, PvpRelation>{};

  final locations = buildFriendLocationsFromUsers(
    applyPvpRelationsToChallengeCounts(
      gameOn ? presence.$4 : withoutGameMapMarks(presence.$4),
      pvpRelations,
    ),
    overrides: overrides,
    challengeOverrides: gameOn ? challengeOverrides : const {},
  );

  final zoom = ref.watch(mapZoomLevelNotifierProvider);
  final trimmedName = displayName.trim();

  // Always include native self (Local live GPS, Global latched).
  final List<FriendLocation> markers;
  double? selfLat;
  double? selfLng;
  final locNotifier = ref.read(mapUserLocationNotifierProvider.notifier);
  if (zoom == MapZoomLevel.local) {
    // Select the coordinate pair, not the Position: geolocator's == includes
    // the timestamp, so every 1 Hz fix rebuilt the whole marker list even
    // while standing still.
    final live = ref.watch(_selfFixProvider);
    final fallback = locNotifier.lastWalkFix;
    if (live != null) {
      selfLat = live.$1;
      selfLng = live.$2;
    } else if (fallback != null) {
      selfLat = fallback.latitude;
      selfLng = fallback.longitude;
    } else {
      scheduleMicrotask(() {
        if (!ref.mounted) {
          return;
        }
        unawaited(locNotifier.ensureListening());
      });
    }
  } else {
    final latch = ref.watch(globalSelfPinLatchProvider);
    selfLat = latch?.lat;
    selfLng = latch?.lng;
    if (selfLat == null || selfLng == null) {
      // Watch GPS until we can place self (rebuild once first fix arrives).
      // After latch is set we stop watching so walking does not move the pin.
      final live = ref.watch(_selfFixProvider);
      final fallback = locNotifier.lastWalkFix;
      final pos =
          live ??
          (fallback == null ? null : (fallback.latitude, fallback.longitude));
      if (pos != null) {
        selfLat = pos.$1;
        selfLng = pos.$2;
        scheduleMicrotask(() {
          if (!ref.mounted) {
            return;
          }
          ref.read(globalSelfPinLatchProvider.notifier).ensureLatched();
        });
      } else {
        scheduleMicrotask(() {
          if (!ref.mounted) {
            return;
          }
          unawaited(locNotifier.ensureListening());
        });
      }
    }
  }
  final overlayGenesis = ref.watch(
    chatOverlayNotifierProvider.select(
      (s) => (
        showingQuestionnaire: s.showingQuestionnaire,
        genesisHatchRevealPending: s.genesisHatchRevealPending,
        genesisHatchMeetPrompt: s.genesisHatchMeetPrompt,
        v3CurrentStep: s.v3CurrentStep,
        v3State: s.v3State,
        v3Scenario: s.v3Scenario,
        genesisSubmitError: s.genesisSubmitError,
      ),
    ),
  );
  final hatchingPhase = ref.watch(hatchingStateProvider);
  final scenario = overlayGenesis.v3Scenario?.trim() ?? '';
  final expectAvatarBytes = shouldExposeHatchedAvatarBytes(
    profile: profile,
    showingQuestionnaire: overlayGenesis.showingQuestionnaire,
    genesisHatchRevealPending: overlayGenesis.genesisHatchRevealPending,
    genesisHatchMeetPrompt: overlayGenesis.genesisHatchMeetPrompt,
    v3CurrentStep: overlayGenesis.v3CurrentStep,
    hatchingInProgress: hatchingPhase.showsHatchedAvatarUnderBlast,
    chatGenesisState: overlayGenesis.v3State,
    namePromptReady: scenario.isNotEmpty,
    namePromptLoadFailed:
        overlayGenesis.genesisSubmitError ==
        InteractionConstants.genesisNamePromptLoadError,
    hatchRevealedThisSession: ref
        .read(hatchingStateProvider.notifier)
        .blastAlreadyShown,
  );
  final gatedAvatar = expectAvatarBytes
      ? ((avatarUrl != null && avatarUrl.trim().isNotEmpty)
            ? avatarUrl.trim()
            : profile?.resolvedAvatarUrl)
      : null;

  // Local embryo stays on the Flutter hero (240px). Global always uses a
  // native self pin so the 240px hero does not cover the world map.
  // The Flutter hero owns self through the hatch + naming ceremony.
  final heroOwnsSelf = heroOwnsSelfDuringHatch(
    showingQuestionnaire: overlayGenesis.showingQuestionnaire,
    genesisHatchRevealPending: overlayGenesis.genesisHatchRevealPending,
    genesisHatchMeetPrompt: overlayGenesis.genesisHatchMeetPrompt,
    hatchingPhase: hatchingPhase,
  );
  final paintNativeSelf =
      !heroOwnsSelf &&
      WorldMarkerMetrics.paintsNativeSelfMarker(
        exposeHatchedAvatar: expectAvatarBytes,
        level: zoom,
      );
  if (paintNativeSelf) {
    markers = ensureSelfMapMarker(
      locations,
      userId: currentUserId,
      name: trimmedName.isNotEmpty
          ? trimmedName
          : (profile?.resolvedDisplayName ?? 'You'),
      avatar: gatedAvatar,
      avatarId: profile?.avatarImages?.avatarId,
      avatarVersion: profile?.avatarImages?.avatarVersion,
      latitude: selfLat,
      longitude: selfLng,
      isGenesisCompleted: expectAvatarBytes,
      genesisOnboardingStep: profile?.resolvedGenesisOnboardingStep ?? 0,
      growth: profile?.growth,
    );
  } else {
    markers = omitSelfMapMarker(locations, userId: currentUserId);
  }

  final hideKeys = ref.watch(encounterMapHiddenKeysProvider);
  final (blocked, hiddenNpcs) = ref.watch(
    safetyProvider.select((s) => (s.blockedUserIds, s.hiddenNpcIds)),
  );
  var visible = EncounterMapHideRules.filterFriends(markers, hideKeys);
  // Blocked users and NPCs reported this session are not drawn.
  if (blocked.isNotEmpty || hiddenNpcs.isNotEmpty) {
    visible = visible
        .where(
          (f) =>
              !blocked.contains(f.userId.trim()) &&
              !hiddenNpcs.contains(f.userId.trim()),
        )
        .toList();
  }

  // Keep Global markers (incl. self) even if presence is stuck on queued.
  return AsyncData(visible);
});

/// True when native self pin is ready so [PersistentAvatarLayer] can hide.
///
/// Local and Global both use the SymbolLayer self pin (feet on GPS).
final globalSelfPinReadyProvider = Provider<bool>((ref) {
  // Search fly-to: self is a map pin; hide PersistentAvatar.
  if (ref.watch(mapPinSelfOnMapProvider)) {
    return true;
  }
  final users = ref.watch(mapViewportUsersProvider);
  final selfId = ref.watch(userIdProvider)?.trim() ?? '';
  if (selfId.isEmpty) {
    return false;
  }
  final inViewport = users.maybeWhen(
    data: (list) => list.any((f) => f.userId == selfId),
    orElse: () => false,
  );
  if (!inViewport) {
    return false;
  }
  // Keep PersistentAvatar until native self is on the style.
  return ref.watch(nativeSelfPinPaintedProvider);
});

/// Inserts or overrides the current user marker at [latitude]/[longitude].
List<FriendLocation> ensureSelfMapMarker(
  List<FriendLocation> locations, {
  required String? userId,
  required String name,
  String? avatar,
  String? avatarId,
  int? avatarVersion,
  double? latitude,
  double? longitude,
  bool isGenesisCompleted = true,
  int genesisOnboardingStep = 0,
  double? growth,
}) {
  final id = userId?.trim() ?? '';
  if (id.isEmpty || latitude == null || longitude == null) {
    return locations;
  }

  final self = FriendLocation(
    userId: id,
    name: name,
    avatar: avatar,
    avatarId: avatarId,
    avatarVersion: avatarVersion,
    latitude: latitude,
    longitude: longitude,
    isActive: true,
    relationship: FriendRequestStatus.friends,
    isGenesisCompleted: isGenesisCompleted,
    genesisOnboardingStep: genesisOnboardingStep,
    growth: growth,
  );

  final others = locations.where((f) => f.userId != id).toList(growable: true);
  others.insert(0, self);
  return others;
}

/// Drop the current user from viewport rows so Local does not paint a twin
/// embryo next to the Flutter hero during Genesis / pre-hatch.
List<FriendLocation> omitSelfMapMarker(
  List<FriendLocation> locations, {
  required String? userId,
}) {
  final id = userId?.trim() ?? '';
  if (id.isEmpty) {
    return locations;
  }
  return locations.where((f) => f.userId != id).toList(growable: false);
}

/// Presence rows for a player with game features off: NPCs (and their own
/// shadow taking shape) are left out, and friends lose the PvP nudge.
List<FriendSearchUser> withoutGameMapMarks(List<FriendSearchUser> users) {
  return [
    for (final u in users)
      if (!u.isNpc) u.withChallengeCount(0),
  ];
}

/// Per-viewer PvP nudge for presence rows.
///
/// Rows carrying the server's `pvp.state` already have an actionable
/// `challengeCount` (1 only when the viewer can act) — keep it. Legacy rows
/// without it fall back to the relation learned from PvP events, since an
/// old gateway count lights both players of a live match.
List<FriendSearchUser> applyPvpRelationsToChallengeCounts(
  List<FriendSearchUser> users,
  Map<String, PvpRelation> relations,
) {
  if (relations.isEmpty) {
    return users;
  }
  return [
    for (final u in users)
      switch (relations[u.userId]) {
        final relation? when u.pvpState == null => u.withChallengeCount(
          relation.isActionable ? 1 : 0,
        ),
        _ => u,
      },
  ];
}
