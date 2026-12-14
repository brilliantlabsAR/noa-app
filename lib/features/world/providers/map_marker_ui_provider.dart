import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/features/avatar/growth_hud_state_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/services/npc_map_invite_launcher.dart';
import 'package:noa/features/world/utils/world_marker_tap_policy.dart';
import 'package:noa/models/friend_search_user.dart';

/// Shared marker selection + profile overlay state for World map taps.
///
/// Used by [WorldPage] markers for Local/Global tap + profile overlay.
class MapMarkerUiState {
  const MapMarkerUiState({
    this.selectedUserId,
    this.selectedHint,
    this.openProfile,
    this.overlayOrigin = Alignment.topCenter,
    this.overlayOriginRect,
    this.overlayOriginUserId,
  });

  final String? selectedUserId;

  /// Second line under the selected pin's name (e.g. "Walk 21 m closer").
  /// Belongs to that selection only.
  final String? selectedHint;
  final FriendProfileData? openProfile;
  final Alignment overlayOrigin;

  /// Screen box (global) of the map face the last tap landed on, and whose
  /// face it is. The profile card flies its avatar from and back to this
  /// box, only for that user: a card opened from a list has no map face.
  final Rect? overlayOriginRect;
  final String? overlayOriginUserId;

  /// The take-off box for [userId]'s card; null when the last tap was not
  /// on that user's map face.
  Rect? originRectFor(String userId) =>
      overlayOriginUserId == userId ? overlayOriginRect : null;

  MapMarkerUiState copyWith({
    String? selectedUserId,
    String? selectedHint,
    FriendProfileData? openProfile,
    Alignment? overlayOrigin,
    bool clearSelected = false,
    bool clearProfile = false,
    bool clearOriginRect = false,
  }) {
    final nextSelected = clearSelected
        ? null
        : (selectedUserId ?? this.selectedUserId);
    return MapMarkerUiState(
      selectedUserId: nextSelected,
      // A hint is dropped with its selection, and never carried to another pin.
      selectedHint: nextSelected == null
          ? null
          : (selectedHint ??
                (nextSelected == this.selectedUserId
                    ? this.selectedHint
                    : null)),
      openProfile: clearProfile ? null : (openProfile ?? this.openProfile),
      overlayOrigin: overlayOrigin ?? this.overlayOrigin,
      overlayOriginRect: clearOriginRect ? null : overlayOriginRect,
      overlayOriginUserId: clearOriginRect ? null : overlayOriginUserId,
    );
  }
}

class MapMarkerUiNotifier extends Notifier<MapMarkerUiState> {
  @override
  MapMarkerUiState build() => const MapMarkerUiState();

  /// [faceRect] / [faceUserId]: the tapped map face (global box), when the
  /// tap hit one; every tap replaces the last one's.
  void recordTapDown(Alignment origin, {Rect? faceRect, String? faceUserId}) {
    final s = state;
    state = MapMarkerUiState(
      selectedUserId: s.selectedUserId,
      selectedHint: s.selectedHint,
      openProfile: s.openProfile,
      overlayOrigin: origin,
      overlayOriginRect: faceUserId == null ? null : faceRect,
      overlayOriginUserId: faceRect == null ? null : faceUserId,
    );
  }

  bool _isSelf(FriendLocation friend) {
    final me = ref.read(userIdProvider)?.trim() ?? '';
    if (me.isEmpty) {
      return false;
    }
    return friend.userId.trim() == me;
  }

  void _openAttributes() {
    state = state.copyWith(clearSelected: true, clearProfile: true);
    ref.read(growthHudOpenProvider.notifier).open();
  }

  void handleFirstTap(FriendLocation friend, MapZoomLevel level) {
    // Own avatar always opens Attributes — never friend profile/challenge.
    if (_isSelf(friend)) {
      _openAttributes();
      return;
    }
    // Local NPC → its card (Talk / Walk closer, Report); Talk runs the
    // same start a tap used to.
    if (WorldMarkerTapPolicy.npcStartsEncounterOnFirstTap(friend, level)) {
      state = state.copyWith(
        openProfile: FriendProfileData.fromFriendLocation(friend),
        clearSelected: true,
      );
      return;
    }
    state = state.copyWith(selectedUserId: friend.userId, clearProfile: true);
  }

  void handleSecondTap(FriendLocation friend, MapZoomLevel level) {
    if (_isSelf(friend)) {
      _openAttributes();
      return;
    }
    // Selected only to show "walk closer" — a tap tries the NPC again.
    if (state.selectedHint != null &&
        state.selectedUserId == friend.userId &&
        WorldMarkerTapPolicy.npcStartsEncounterOnFirstTap(friend, level)) {
      handleFirstTap(friend, level);
      return;
    }
    if (WorldMarkerTapPolicy.npcDeselectOnSecondTap(friend, level)) {
      if (state.selectedUserId == friend.userId) {
        state = state.copyWith(clearSelected: true);
      }
      return;
    }
    state = state.copyWith(
      openProfile: FriendProfileData.fromFriendLocation(friend),
      clearSelected: true,
    );
  }

  /// The NPC card's Talk: starts [npc] like an invite tap. Returns the
  /// "Walk N m closer" line when it is out of reach; null otherwise.
  Future<({bool started, String? hint})> talkToNpc(FriendLocation npc) async {
    String? hint;
    final started = await NpcMapInviteLauncher.tryStart(
      ref,
      npc,
      onHint: (_, line) => hint = line,
    );
    return (started: started, hint: hint);
  }

  /// The server refused [npc] as `too_far`: remember that its `!` (if any)
  /// waived nothing and reopen its card, which re-measures and shows how far
  /// to walk instead of a Talk that would be refused again.
  void npcRefusedTooFar(FriendLocation npc, Map<String, dynamic> serverFlat) {
    NpcMapInviteLauncher.noteServerTooFar(npc, serverFlat: serverFlat);
    state = state.copyWith(
      openProfile: FriendProfileData.fromFriendLocation(npc),
      clearSelected: true,
    );
  }

  /// Meters left before the NPC card's Talk can start [npc]; null = now.
  Future<int?> npcWalkCloserMeters(
    FriendLocation npc, {
    bool reloadSavedInvites = true,
  }) => NpcMapInviteLauncher.walkCloserMeters(
    ref,
    npc,
    reloadSavedInvites: reloadSavedInvites,
  );

  /// Selects [userId] with a second label line under its name.
  void showSelectedHint(String userId, String hint) {
    state = state.copyWith(
      selectedUserId: userId,
      selectedHint: hint,
      clearProfile: true,
    );
  }

  void selectUser(String userId) {
    state = state.copyWith(selectedUserId: userId, clearProfile: true);
  }

  void clearHighlight() {
    state = state.copyWith(
      clearSelected: true,
      clearProfile: true,
      clearOriginRect: true,
    );
  }

  void closeProfile({bool clearSelection = true}) {
    state = state.copyWith(
      clearProfile: true,
      clearSelected: clearSelection,
      clearOriginRect: true,
    );
  }

  /// Opens a friend's card from outside the map (push tap, Friends list).
  /// The card reloads name, avatar, relationship and stats itself; the
  /// player's own id opens Attributes, like tapping their own avatar.
  ///
  /// [relationship]: what the opener knows; a wave can come from a stranger,
  /// and their card must not offer Challenge until the reload says friends.
  void openFriendCard({
    required String userId,
    required String name,
    String? avatarUrl,
    FriendRequestStatus relationship = FriendRequestStatus.friends,
  }) {
    final me = ref.read(userIdProvider)?.trim() ?? '';
    if (me.isNotEmpty && userId.trim() == me) {
      _openAttributes();
      return;
    }
    state = state.copyWith(
      openProfile: FriendProfileData(
        userId: userId,
        name: name,
        avatarUrl: avatarUrl,
        relationship: relationship,
      ),
      clearSelected: true,
      // Opened from a push or a list: no map face to fly from.
      clearOriginRect: true,
    );
  }

  /// The player's own Attributes page.
  void openOwnAttributes() => _openAttributes();

  void setOpenProfile(FriendProfileData profile) {
    state = state.copyWith(openProfile: profile);
  }

  void mergeOpenProfile(FriendProfileData profile) {
    state = state.copyWith(openProfile: profile);
  }
}

final mapMarkerUiProvider =
    NotifierProvider<MapMarkerUiNotifier, MapMarkerUiState>(
      MapMarkerUiNotifier.new,
    );
