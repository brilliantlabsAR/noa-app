import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:geolocator/geolocator.dart';
import 'package:noa/widgets/game_off_badge.dart';
import 'package:noa/services/game/game_mode_gate.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/models/game/pvp_answer_clock.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/core/theme/app_colors.dart';
import 'package:noa/core/utils/avatar_cache_key.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/world/theme/world_theme.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/services/map_presence_store.dart';
import 'package:noa/features/world/services/profile_detail_cache.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/providers/map_user_location_provider.dart';
import 'package:noa/features/world/services/friend_service.dart';
import 'package:noa/features/world/widgets/friend_profile_attributes_panel.dart';
import 'package:noa/features/world/utils/world_marker_avatar.dart';
import 'package:noa/models/api/friend_stats_detail.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/player_npc_summary.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';
import 'package:noa/core/utils/show_toast.dart';
import 'package:noa/core/api/repositories/safety_repository.dart';
import 'package:noa/services/safety_service.dart';
import 'package:noa/widgets/components/base_context_menu.dart';
import 'package:noa/widgets/components/report_dialog.dart';
import 'package:noa/features/world/widgets/npc_creator_line.dart';
import 'package:noa/features/world/widgets/profile_avatar_flight.dart';
import 'package:noa/features/world/widgets/profile_wave_button.dart';
import 'package:noa/models/user_wave.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/noa_avatar.dart';
import 'package:noa/widgets/noa_avatar_cache.dart';
import 'package:noa/features/world/constants/map_native_layer_constants.dart';
import 'package:noa/widgets/noa_avatar_loader.dart';
import 'package:noa/widgets/pvp_answer_clock_view.dart';
import 'package:noa/widgets/candy/candy.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Internal state enums
// ─────────────────────────────────────────────────────────────────────────────

enum _ProfileCardMode { info, requestSent }

// ─────────────────────────────────────────────────────────────────────────────
// FriendProfileOverlay
// ─────────────────────────────────────────────────────────────────────────────

/// Full-content-area profile card that slides up from the bottom of the map.
/// A friend's card adds the sections of their own Attributes page below the
/// name box ([FriendProfileAttributesPanel]); other cards stay minimal.
///
/// The card action adapts to the relationship:
///
/// - [FriendRequestStatus.friends]         → "Challenge" button
/// - [FriendRequestStatus.none]            → "Connect" button → "Sent ✓"
/// - [FriendRequestStatus.pendingReceived] → Accept + Reject (friend request)
/// - [FriendRequestStatus.pendingSent]     → disabled "Pending…"
/// - Active PvP (`lastChallengeData`)      → "Open Challenge" (routes like inbox)
///
/// [onChallenge] starts the challenge wizard on the home overlay.
/// [onOpenChallenge] swipes home first, then boots PvP from `lastChallengeData`.
class FriendProfileOverlay extends ConsumerStatefulWidget {
  final FriendProfileData profile;
  final VoidCallback onClose;
  final VoidCallback onChallenge;

  final Future<void> Function(FriendProfileData profile) onOpenChallenge;

  /// 💬 Message, shown for a friend (Posts & Chat DMs).
  final void Function(FriendProfileData profile)? onMessage;

  /// The [Alignment] within the overlay that the scale animation originates
  /// from. Pass the normalized position of the tapped avatar so the card
  /// appears to grow from that exact screen location.
  ///
  /// Defaults to [Alignment.topCenter] if not provided.
  final Alignment scaleOrigin;

  /// Screen box (global) of the map face this card was opened from. With
  /// it the avatar flies out of that face into the card and lands back on
  /// it when the card closes; without it (list, push) the avatar springs
  /// in at its place.
  final Rect? originRect;

  const FriendProfileOverlay({
    required this.profile,
    required this.onClose,
    required this.onChallenge,
    required this.onOpenChallenge,
    this.onMessage,
    this.scaleOrigin = Alignment.topCenter,
    this.originRect,
    super.key,
  });

  @override
  ConsumerState<FriendProfileOverlay> createState() =>
      _FriendProfileOverlayState();
}

class _FriendProfileOverlayState extends ConsumerState<FriendProfileOverlay>
    with SingleTickerProviderStateMixin {
  static final _log = Logger('FriendProfileOverlay');

  // ── Animation fields ──
  // Three-phase shared-element-style reveal:
  //   Phase 1 [0–72 %] : Entire card scales up from topCenter (easeOutCubic)
  //   Phase 2 [8–88 %] : Avatar inside springs in via easeOutBack (overshoot)
  //   Phase 3 [52–100%] : Text content + close button fade in
  late AnimationController _ctrl;
  late Animation<double> _cardScale;
  late Animation<double> _avatarScale;
  late Animation<double> _contentOpacity;

  // ── Avatar flight (map face ↔ card), see [ProfileAvatarFlight] ──
  /// Inside the card's scale, same size as the overlay: offsets measured
  /// against it are the card's resting layout, whatever the scale is now.
  final GlobalKey _cardLayoutKey = GlobalKey();
  final GlobalKey _avatarSlotKey = GlobalKey();

  /// Take-off box and the avatar's slot, both in overlay coordinates. Set
  /// after the first layout; until then there is nothing to fly between.
  Rect? _flightFrom;
  Rect? _flightTo;

  bool get _flies => widget.originRect != null;

  /// Whether the viewer can wave at this player, from the profile read.
  /// Null until it answers, and for good on a server without waves: the
  /// card then has no 👋.
  UserWaveState? _wave;

  _ProfileCardMode _cardMode = _ProfileCardMode.info;
  bool _loading = false;

  /// NPC card: "Walk N m closer" while out of reach; null = Talk.
  String? _npcWalkHint;

  /// NPC card: the first distance check has answered.
  bool _npcReachChecked = false;
  int _npcReachGeneration = 0;
  DateTime? _npcLastReachCheck;
  Timer? _npcReachTimer;
  ProviderSubscription<AsyncValue<Position?>>? _npcLocationSub;
  ProviderSubscription<int>? _npcInviteSub;
  bool _statsLoading = false;

  /// NPC card: the full image is in the avatar cache, so it replaces the
  /// pin's thumbnail (see [_preloadNpcFullAvatar]).
  bool _npcFullAvatarReady = false;
  late FriendProfileData _profileData;
  late FriendRequestStatus _rel;
  final GlobalKey _socialMenuKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _profileData = widget.profile;
    _rel = widget.profile.relationship;

    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );

    // Phase 1: card background expands from the avatar area
    _cardScale = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.00, 0.72, curve: Curves.easeOutCubic),
    );

    // Phase 2: avatar image springs in with overshoot (shared-element feel)
    _avatarScale = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.08, 0.88, curve: Curves.easeOutBack),
    );

    // Phase 3: text + actions fade in after card is open
    _contentOpacity = CurvedAnimation(
      parent: _ctrl,
      curve: const Interval(0.52, 1.00, curve: Curves.easeOut),
    );

    if (_flies) {
      // The card's own avatar shows only at rest; rebuild when the
      // animation starts or ends so it swaps with the flying one.
      _ctrl.addStatusListener(_onFlightStatus);
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureFlight());
    }
    _ctrl.forward();
    _startProfileLoads();
  }

  void _onFlightStatus(AnimationStatus _) {
    if (mounted) {
      setState(() {});
    }
  }

  /// Reads where the avatar takes off (the map face) and where it sits in
  /// the card. Called after the first layout and again before closing: the
  /// card may have been scrolled since.
  void _measureFlight() {
    if (!mounted || !_flies) {
      return;
    }
    final overlay = context.findRenderObject();
    final card = _cardLayoutKey.currentContext?.findRenderObject();
    final slot = _avatarSlotKey.currentContext?.findRenderObject();
    if (overlay is! RenderBox ||
        card is! RenderBox ||
        slot is! RenderBox ||
        !overlay.hasSize ||
        !slot.hasSize) {
      return;
    }
    final origin = widget.originRect!;
    final from = overlay.globalToLocal(origin.topLeft) & origin.size;
    final to = slot.localToGlobal(Offset.zero, ancestor: card) & slot.size;
    if (from == _flightFrom && to == _flightTo) {
      return;
    }
    setState(() {
      _flightFrom = from;
      _flightTo = to;
    });
  }

  /// Open on cached map/search data immediately; soft-refresh via
  /// GET /users/{id}/. An NPC card only measures how far the NPC is.
  void _startProfileLoads() {
    if (_profileData.isNpc) {
      _watchNpcReach();
      _preloadNpcFullAvatar();
      return;
    }
    _loadFriendStatsIfNeeded();
    _resolveFriendRequestIdIfNeeded();
    unawaited(_softRefreshFromUserApi());
  }

  /// PvP lives between friends only; a non-friend card offers Connect.
  bool get _shouldLoadFriendStats =>
      !_profileData.isNpc && _rel == FriendRequestStatus.friends;

  bool get _hasIncomingPvpChallenge {
    final id = _incomingChallengeId;
    return id != null && id.isNotEmpty;
  }

  /// Show cached profile first; refresh from `GET /api/users/{id}/` and patch MMKV.
  ///
  /// Keeps the map low-res avatar painted until the detail hi-res image is
  /// downloaded, then swaps — avoids blur/loader flash on open.
  Future<void> _softRefreshFromUserApi() async {
    final id = _profileData.userId.trim();
    if (id.isEmpty) {
      return;
    }
    final mapAvatarUrl = _profileData.avatarUrl;
    final mapAvatarId = _profileData.avatarId;
    final mapAvatarVersion = _profileData.avatarVersion;
    // Card closed and opened again within a few seconds: reuse that read
    // (with its own start time, so a newer live friend change still wins).
    // It already updated friend status and the map the first time, and
    // must not write its older values over newer ones now.
    final saved = ProfileDetailCache.fresh(id);
    final readStartedAt = saved?.fetchedAt ?? DateTime.now();
    final session = ProfileDetailCache.session;
    try {
      final user =
          saved?.user ??
          await ref.read(friendServiceProvider).fetchDiscoverUser(id);
      if (!mounted) {
        return;
      }
      // A friend event or tap while the read was in flight is newer: keep
      // its relationship, take only names / avatar from the read.
      final liveNewer = FriendRelationshipApplier.lastLiveWriteAt.isAfter(
        readStartedAt,
      );

      if (saved == null) {
        ProfileDetailCache.put(user, readStartedAt, startedInSession: session);
        FriendRelationshipApplier.apply(
          ref,
          userId: user.userId,
          status: user.relationship,
          displayName: user.displayName,
          friendRequestId: user.friendRequestId,
          clearRequestId:
              (user.friendRequestId == null ||
              user.friendRequestId!.trim().isEmpty),
          readStartedAt: readStartedAt,
        );

        // Map stays on WS thumbs — never push hi-res into presence MMKV.
        final mapRowChanged = await MapPresenceStore.mergeUserProfile(user);
        if (!mounted) {
          return;
        }
        // Repaint the map only when its row for this player really changed.
        if (mapRowChanged) {
          ref.read(mapPresenceProvider.notifier).refreshVisibleFromStore();
        }
      }

      // A reused read can be older than what the card opened with (a
      // request accepted elsewhere, say): keep the card's own friend state
      // then, exactly as when a live change beat the read.
      final keepFriendState = liveNewer || saved != null;
      // Merge non-avatar fields immediately; keep map thumb until hi-res ready.
      final merged = FriendProfileData.mergeFromSearchUser(_profileData, user)
          .copyWith(
            avatarUrl: mapAvatarUrl,
            avatarId: mapAvatarId,
            avatarVersion: mapAvatarVersion,
            relationship: keepFriendState ? _rel : null,
            // A reused read's request id can be old too (a live change
            // keeps its previous handling: the read's id).
            friendRequestId: saved != null
                ? _profileData.friendRequestId
                : null,
            clearFriendRequestId:
                saved != null && _profileData.friendRequestId == null,
          );
      setState(() {
        _profileData = merged;
        _wave = user.wave;
      });
      if (!keepFriendState) {
        _setRelationship(user.relationship);
      }

      final hiUrl = user.avatar?.trim() ?? '';
      final rawId = user.avatarId?.trim() ?? '';
      if (hiUrl.isEmpty || rawId.isEmpty || user.avatarVersion == null) {
        return;
      }
      // Separate cache lane so map thumbs under id@version stay intact.
      // Key shape must match buildAvatarCacheKey(avatarId, version).
      final profileAvatarId = '$rawId#profile';
      final profileKey = buildAvatarCacheKey(
        profileAvatarId,
        user.avatarVersion,
      );
      if (profileKey == null || profileKey.isEmpty) {
        return;
      }
      await NoaAvatarCache.load(cacheKey: profileKey, url: hiUrl);
      if (!mounted) {
        return;
      }
      setState(() {
        _profileData = _profileData.copyWith(
          avatarUrl: hiUrl,
          avatarId: profileAvatarId,
          avatarVersion: user.avatarVersion,
        );
      });
    } catch (e) {
      _log.fine('soft refresh GET /api/users/$id/ failed: $e');
    }
  }

  Future<void> _resolveFriendRequestIdIfNeeded() async {
    if (_rel != FriendRequestStatus.pendingReceived) {
      return;
    }
    if (_profileData.friendRequestId?.trim().isNotEmpty == true) {
      return;
    }
    // Prefer inbox (instant). Authoritative id also arrives via soft
    // `GET /api/users/{id}/` refresh — do not double-fetch here.
    final fromInbox = resolveFriendRequestIdFromInbox(ref, _profileData.userId);
    if (fromInbox != null && fromInbox.isNotEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _profileData = _profileData.copyWith(friendRequestId: fromInbox);
      });
    }
  }

  Future<void> _loadFriendStatsIfNeeded() async {
    if (!_shouldLoadFriendStats || _statsLoading) {
      return;
    }
    setState(() {
      _statsLoading = true;
    });
    final readStartedAt = DateTime.now();
    try {
      final detail = await ref
          .read(friendServiceProvider)
          .fetchFriendStats(_profileData.userId);
      if (!mounted) {
        return;
      }
      setState(() {
        _profileData = FriendProfileData.mergeStats(_profileData, detail);
        _statsLoading = false;
      });
      // Gateway contract: `lastChallengeData` is this pair's `pvp` object.
      final raw = detail.lastChallengeDataRaw;
      final fromStats = PvpRelation.isPvpObject(raw)
          ? PvpRelation.fromPvpObject(raw!)
          : null;
      if (fromStats != null && fromStats.opponentId == _profileData.userId) {
        applyPvpRelation(
          ref.read(pvpRelationsProvider.notifier),
          fromStats,
          readStartedAt: readStartedAt,
        );
        return;
      }
      unawaited(_refreshPvpRelation());
    } catch (e) {
      _log.warning('fetchFriendStats failed: $e');
      if (mounted) {
        setState(() {
          _statsLoading = false;
        });
      }
    }
  }

  /// Re-read whose turn it is for a known challenge with this user (missed
  /// pushes). The gateway's count cannot tell "your move" from "waiting".
  Future<void> _refreshPvpRelation() async {
    final userId = _profileData.userId;
    final challengeId =
        ref.read(pvpRelationsProvider)[userId]?.challengeId ??
        _incomingChallengeId;
    if (challengeId == null || challengeId.isEmpty) {
      return;
    }
    final readStartedAt = DateTime.now();
    try {
      final data = await ref
          .read(gameRepositoryProvider)
          .getPvpChallenge(challengeId);
      final pvp = pvpJsonObject(data, 'pvp');
      final relation = pvp != null ? PvpRelation.fromPvpObject(pvp) : null;
      if (!mounted || relation == null || relation.opponentId != userId) {
        return;
      }
      applyPvpRelation(
        ref.read(pvpRelationsProvider.notifier),
        relation,
        readStartedAt: readStartedAt,
      );
    } catch (e) {
      _log.fine('PvP challenge state refresh failed: $e');
    }
  }

  @override
  void dispose() {
    _npcReachTimer?.cancel();
    _npcLocationSub?.close();
    _npcInviteSub?.close();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(FriendProfileOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profile.userId != widget.profile.userId) {
      setState(() {
        _profileData = widget.profile;
        _rel = widget.profile.relationship;
        _loading = false;
        _npcWalkHint = null;
        _npcReachChecked = false;
      });
      _startProfileLoads();
    } else if (widget.profile.isNpc) {
      // Live marker update (invite badge, position): re-measure only.
      final npc = widget.profile.npc!;
      final before = _profileData.npc;
      if (before == null || npcCardFieldsChanged(before, npc)) {
        _profileData = _profileData.copyWith(npc: npc);
        _scheduleNpcReachCheck();
      }
    } else {
      final p = widget.profile;
      final op = oldWidget.profile;
      final avatarChanged =
          op.avatarUrl != p.avatarUrl ||
          op.avatarId != p.avatarId ||
          op.avatarVersion != p.avatarVersion;
      final challengeChanged =
          op.incomingChallengeId != p.incomingChallengeId ||
          op.incomingChallengeText != p.incomingChallengeText;
      final otherChanged =
          op.name != p.name ||
          op.isGenesisCompleted != p.isGenesisCompleted ||
          op.genesisOnboardingStep != p.genesisOnboardingStep ||
          op.friendRequestId != p.friendRequestId;
      if (avatarChanged || challengeChanged || otherChanged) {
        // In-flight taps keep their spinner (`_loading` is theirs to clear);
        // the hi-res avatar from the soft refresh is only replaced by a new
        // map avatar.
        setState(() {
          _profileData = _profileData.copyWith(
            name: p.name,
            avatarUrl: avatarChanged ? p.avatarUrl : null,
            avatarId: avatarChanged ? p.avatarId : null,
            avatarVersion: avatarChanged ? p.avatarVersion : null,
            isGenesisCompleted: p.isGenesisCompleted,
            genesisOnboardingStep: p.genesisOnboardingStep,
            incomingChallengeId: p.incomingChallengeId,
            incomingChallengeText: p.incomingChallengeText,
            clearIncomingChallenge: p.incomingChallengeId == null,
            friendRequestId: p.friendRequestId,
            clearFriendRequestId: p.friendRequestId == null,
          );
        });
      }
      if (op.relationship != p.relationship) {
        _setRelationship(p.relationship);
      } else if (challengeChanged && _hasIncomingPvpChallenge) {
        _loadFriendStatsIfNeeded();
      }
    }
  }

  /// One place a relationship change lands (map merge, live override, the
  /// card's own read): resets the sent-request card and loads what the new
  /// state shows.
  void _setRelationship(FriendRequestStatus next) {
    if (_profileData.isNpc || next == _rel) {
      return;
    }
    setState(() {
      _rel = next;
      _profileData = _profileData.copyWith(relationship: next);
      if (next != FriendRequestStatus.pendingSent) {
        _cardMode = _ProfileCardMode.info;
      }
    });
    if (next == FriendRequestStatus.pendingReceived) {
      _resolveFriendRequestIdIfNeeded();
    }
    if (next == FriendRequestStatus.friends) {
      _loadFriendStatsIfNeeded();
    }
  }

  Future<void> _dismiss() async {
    _measureFlight();
    await _ctrl.reverse();
    widget.onClose();
  }

  /// Close the card, then fly the Local map to this friend's NPC (same pin
  /// as My NPCs → location). The fly waits a frame so it overrides the
  /// recentre-on-me that closing the card starts.
  Future<void> _showNpcOnMap(PlayerNpcSummary npc) async {
    final lat = npc.lat;
    final lng = npc.long;
    if (lat == null || lng == null) {
      return;
    }
    HapticFeedback.selectionClick();
    final navigate = ref.read(mapNavigateProvider.notifier);
    // The card can be open over MiniApps; the map is on Home.
    await ensureShellTab(ref.read, ShellTab.home);
    if (!mounted) {
      return;
    }
    await _dismiss();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      navigate.navigateTo(
        MapNavPoint(
          lat,
          lng,
          npcPin: MapNavNpcPin(
            npcId: npc.npcId,
            name: npc.name,
            imageUrl: npc.isReady ? npc.imageUrl : null,
          ),
        ),
      );
    });
  }

  // ── Actions ──────────────────────────────────────────────────────────────

  Future<void> _handleConnect() async {
    if (_loading) {
      return;
    }
    final allowed = await ref.ensureGenesisCompletedForFeature();
    if (!allowed) {
      return;
    }
    setState(() => _loading = true);
    try {
      final sentId =
          (await ref
                  .read(friendServiceProvider)
                  .sendFriendRequest(_profileData.userId))
              .trim();
      FriendRelationshipApplier.apply(
        ref,
        userId: _profileData.userId,
        status: FriendRequestStatus.pendingSent,
        friendRequestId: sentId.isEmpty ? null : sentId,
      );
      if (mounted) {
        setState(() {
          _rel = FriendRequestStatus.pendingSent;
          _profileData = _profileData.copyWith(
            relationship: FriendRequestStatus.pendingSent,
            friendRequestId: sentId.isEmpty ? null : sentId,
          );
          _cardMode = _ProfileCardMode.requestSent;
          _loading = false;
        });
      }
    } catch (e) {
      _log.warning('sendFriendRequest failed: $e');
      if (mounted) {
        setState(() => _loading = false);
        showToast(
          friendRequestFailureMessage(e),
          context,
          kind: AppToastKind.error,
        );
      }
    }
  }

  String? get _friendRequestId => _profileData.friendRequestId?.trim();

  /// Resolves the friend-request id at action time: the cached value, else the
  /// inbox (the discover API doesn't return it). Caches the result back onto
  /// [_profileData] when recovered from the inbox.
  String? _resolveRequestIdNow() {
    final known = _friendRequestId;
    if (known != null && known.isNotEmpty) {
      return known;
    }
    final fromInbox = resolveFriendRequestIdFromInbox(ref, _profileData.userId);
    if (fromInbox != null && fromInbox.isNotEmpty) {
      _profileData = _profileData.copyWith(friendRequestId: fromInbox);
      return fromInbox;
    }
    return null;
  }

  Future<void> _handleAcceptFriendRequest() async {
    if (_loading) {
      return;
    }
    final requestId = _resolveRequestIdNow();
    if (requestId == null || requestId.isEmpty) {
      if (mounted) {
        showToast(
          'Friend request is still loading. Try again.',
          context,
          kind: AppToastKind.warning,
        );
      }
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(friendServiceProvider).acceptFriendRequest(requestId);
      FriendRelationshipApplier.apply(
        ref,
        userId: _profileData.userId,
        status: FriendRequestStatus.friends,
        friendRequestId: requestId,
        clearRequestId: true,
      );
      // Same as inbox Accept — local dismiss only (backend deletes row).
      localDismissInboxFriendRequestId(ref, requestId);
      if (mounted) {
        await _dismiss();
      }
    } catch (e) {
      _log.warning('acceptFriendRequest failed: $e');
      if (mounted) {
        showToast(
          'Could not accept friend request',
          context,
          kind: AppToastKind.error,
        );
        setState(() => _loading = false);
      }
    }
  }

  /// Withdraw a request this player sent. The server tells both users
  /// (`friend_request_cancelled`); this patches the card straight away.
  Future<void> _handleCancelFriendRequest() async {
    if (_loading) {
      return;
    }
    final requestId = _resolveRequestIdNow();
    if (requestId == null || requestId.isEmpty) {
      if (mounted) {
        showToast(
          'Friend request is still loading. Try again.',
          context,
          kind: AppToastKind.warning,
        );
      }
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(friendServiceProvider).cancelFriendRequest(requestId);
      FriendRelationshipApplier.apply(
        ref,
        userId: _profileData.userId,
        status: FriendRequestStatus.none,
        friendRequestId: requestId,
        clearRequestId: true,
      );
      if (mounted) {
        setState(() {
          _rel = FriendRequestStatus.none;
          _profileData = _profileData.copyWith(
            relationship: FriendRequestStatus.none,
          );
          _cardMode = _ProfileCardMode.info;
          _loading = false;
        });
      }
    } catch (e) {
      _log.warning('cancelFriendRequest failed: $e');
      if (mounted) {
        showToast(
          'Could not cancel friend request',
          context,
          kind: AppToastKind.error,
        );
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _handleRejectFriendRequest() async {
    if (_loading) {
      return;
    }
    final requestId = _resolveRequestIdNow();
    if (requestId == null || requestId.isEmpty) {
      if (mounted) {
        showToast(
          'Friend request is still loading. Try again.',
          context,
          kind: AppToastKind.warning,
        );
      }
      return;
    }
    setState(() => _loading = true);
    try {
      await ref.read(friendServiceProvider).rejectFriendRequest(requestId);
      FriendRelationshipApplier.apply(
        ref,
        userId: _profileData.userId,
        status: FriendRequestStatus.none,
        friendRequestId: requestId,
        clearRequestId: true,
      );
      localDismissInboxFriendRequestId(ref, requestId);
      if (mounted) {
        await _dismiss();
      }
    } catch (e) {
      _log.warning('rejectFriendRequest failed: $e');
      if (mounted) {
        showToast(
          'Could not reject friend request',
          context,
          kind: AppToastKind.error,
        );
        setState(() => _loading = false);
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    // Relationship events reach the card for anyone, on the map or not
    // (search / Play hub cards have no live map row).
    if (!_profileData.isNpc) {
      ref.listen<FriendRequestStatus?>(
        friendRelationshipOverridesProvider.select(
          (m) => m[_profileData.userId],
        ),
        (_, next) {
          if (next != null) {
            _setRelationship(next);
          }
        },
      );
    }
    final size = MediaQuery.of(context).size;

    // SizedBox.expand fills the bounds from WorldPage's Positioned.fill + ClipRRect.
    return LayoutBuilder(
      builder: (context, constraints) {
        final availH =
            constraints.maxHeight.isFinite && constraints.maxHeight > 0
            ? constraints.maxHeight
            : size.height;
        final availW = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : size.width;

        // Below glass header — closes under the header chrome were untappable.
        final headerClearance =
            HeaderSystem.calculateTotalHeaderHeight(context) + 8.0;
        final topGap = math.max(
          headerClearance,
          (availH * 0.04).clamp(12.0, 40.0),
        );
        const minCardHeight = 120.0;
        final maxAvatarBySpace = availH - topGap - minCardHeight;
        final avatarSize = (availH * 0.38)
            .clamp(120.0, 340.0)
            .clamp(0.0, maxAvatarBySpace);

        final cardMargin = (availW * 0.03).clamp(8.0, 16.0);
        final cardPadH = (availW * 0.05).clamp(12.0, 24.0);
        final cardPadV = (availH * 0.018).clamp(10.0, 20.0);
        final nameFontSize = (availH * 0.032).clamp(18.0, 28.0);
        final levelFontSize = (availH * 0.012).clamp(9.0, 12.0);
        final buttonHeight = (availH * 0.057).clamp(38.0, 52.0);
        final buttonFontSize = (availH * 0.015).clamp(10.0, 14.0);
        final rowGap = (availH * 0.008).clamp(4.0, 10.0);
        final sectionGap = (availH * 0.018).clamp(8.0, 20.0);
        // The friend's own Attributes sections, once the stats arrive.
        final showAttributes =
            _isFriend &&
            !_profileData.isNpc &&
            FriendProfileAttributesPanel.hasContent(_profileData);

        final flightFrom = _flightFrom;
        final flightTo = _flightTo;
        // Reduce Motion: no flight, the card's own avatar is just there.
        final flightReady =
            flightFrom != null &&
            flightTo != null &&
            !MediaQuery.disableAnimationsOf(context);
        // In flight the card keeps the avatar's place but does not draw it.
        final cardAvatarShown = !flightReady || _ctrl.isCompleted;

        return SizedBox.expand(
          child: Stack(
            children: [
              ScaleTransition(
                scale: _cardScale,
                alignment: widget.scaleOrigin,
                child: Material(
                  key: _cardLayoutKey,
                  color: Colors.transparent,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: Container(
                          decoration: const BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                WorldTheme.profileGradientTop,
                                WorldTheme.profileGradientBottom,
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(height: topGap),
                              if (_flies)
                                Visibility.maintain(
                                  key: _avatarSlotKey,
                                  visible: cardAvatarShown,
                                  child: _buildAvatar(avatarSize),
                                )
                              else
                                ScaleTransition(
                                  scale: _avatarScale,
                                  child: _buildAvatar(avatarSize),
                                ),
                              FadeTransition(
                                opacity: _contentOpacity,
                                child: Container(
                                  margin: EdgeInsets.only(
                                    left: cardMargin,
                                    right: cardMargin,
                                    bottom: showAttributes
                                        ? sectionGap
                                        : topGap,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.08,
                                        ),
                                        blurRadius: 12,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: cardPadH,
                                    vertical: cardPadV,
                                  ),
                                  child: _buildInfoCard(
                                    nameFontSize: nameFontSize,
                                    levelFontSize: levelFontSize,
                                    buttonHeight: buttonHeight,
                                    buttonFontSize: buttonFontSize,
                                    rowGap: rowGap,
                                    sectionGap: sectionGap,
                                  ),
                                ),
                              ),
                              if (showAttributes)
                                FadeTransition(
                                  opacity: _contentOpacity,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      left: cardMargin,
                                      right: cardMargin,
                                      bottom: topGap,
                                    ),
                                    child: FriendProfileAttributesPanel(
                                      profile: _profileData,
                                      onShowNpcOnMap: (npc) =>
                                          unawaited(_showNpcOnMap(npc)),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        top: headerClearance,
                        right: 12,
                        child: FadeTransition(
                          opacity: _contentOpacity,
                          // The header's ✕: a cream candy square.
                          child: CandyButton(
                            color: CandyStyle.cream,
                            width: 40,
                            faceHeight: 40,
                            radius: 11,
                            semanticLabel: 'Close',
                            onTap: _dismiss,
                            child: const Icon(Icons.close, size: 22),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (flightReady)
                ProfileAvatarFlight(
                  animation: _ctrl,
                  from: flightFrom,
                  to: flightTo,
                  child: _buildAvatar(avatarSize),
                ),
            ],
          ),
        );
      },
    );
  }

  /// The card's own (full-size) picture; map pins use the NPC thumbnail.
  WorldMarkerAvatar _fullAvatar() => _globalFaceWhileLoading(
    resolveWorldMarkerAvatar(
      isGenesisCompleted: _profileData.isGenesisCompleted,
      genesisOnboardingStep: _profileData.genesisOnboardingStep,
      avatarUrl: _profileData.avatarUrl,
      avatarId: _profileData.avatarId,
      avatarVersion: _profileData.avatarVersion,
      userId: _profileData.userId,
      isNpc: _profileData.isNpc,
      npcSlug: _profileData.npc?.profileSlug,
    ),
  );

  /// Opened from a Global crowd face: the map keeps that face's picture
  /// under its own key ([MapNativeLayerConstants.globalFaceKeySuffix]).
  /// While [avatar] is not in memory yet, paint that one, so the card (and
  /// its avatar flight) opens on the face just tapped, not on a loader.
  WorldMarkerAvatar _globalFaceWhileLoading(WorldMarkerAvatar avatar) {
    final key = avatar.cacheKey?.trim() ?? '';
    final url = avatar.networkUrl?.trim() ?? '';
    if (key.isEmpty || url.isEmpty || NoaAvatarCache.cachedBytes(key) != null) {
      return avatar;
    }
    final at = key.lastIndexOf('@');
    if (at <= 0) {
      return avatar;
    }
    final faceKey =
        '${key.substring(0, at)}'
        '${MapNativeLayerConstants.globalFaceKeySuffix}'
        '${key.substring(at)}';
    if (NoaAvatarCache.cachedBytes(faceKey) == null) {
      return avatar;
    }
    return WorldMarkerAvatar(networkUrl: url, cacheKey: faceKey);
  }

  /// NPC card: the pin already downloaded the 256 px thumbnail under its own
  /// key, and the full image lives under another, so without this the card
  /// would sit on a loader until ~1 MB arrives. Show the thumbnail at once
  /// and swap once the full image is cached (the user card does the same with
  /// its hi-res read).
  void _preloadNpcFullAvatar() {
    final full = _fullAvatar();
    final url = full.networkUrl?.trim() ?? '';
    final key = full.cacheKey?.trim() ?? '';
    if (full.useAsset || url.isEmpty || key.isEmpty) {
      return;
    }
    if (NoaAvatarCache.cachedBytes(key) != null) {
      _npcFullAvatarReady = true;
      return;
    }
    unawaited(
      NoaAvatarCache.load(cacheKey: key, url: url).then((bytes) {
        if (mounted && bytes != null && bytes.isNotEmpty) {
          setState(() => _npcFullAvatarReady = true);
        }
      }),
    );
  }

  /// The pin's thumbnail while the NPC's full image is still downloading.
  Widget? _npcThumbPlaceholder(double avatarSize) {
    if (!_profileData.isNpc || _npcFullAvatarReady) {
      return null;
    }
    final npc = _profileData.npc;
    final thumb = resolveNpcThumbMarkerAvatar(
      thumbUrl: npc?.avatarThumb,
      thumbId: npc?.avatarThumbId,
      npcSlug: npc?.profileSlug,
    );
    final url = thumb?.networkUrl?.trim() ?? '';
    final key = thumb?.cacheKey?.trim() ?? '';
    if (url.isEmpty || key.isEmpty) {
      return null;
    }
    return NoaAvatar(
      url: url,
      cacheKey: key,
      size: avatarSize,
      fit: BoxFit.contain,
    );
  }

  Widget _buildAvatar(double avatarSize) {
    final placeholder = _npcThumbPlaceholder(avatarSize);
    if (placeholder != null) {
      return placeholder;
    }
    final resolved = _fullAvatar();
    if (resolved.useAsset) {
      return Image.asset(
        resolved.assetPath!,
        width: avatarSize,
        height: avatarSize,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        errorBuilder: (_, _, _) => _buildFallbackAvatar(avatarSize),
      );
    }
    final url = resolved.networkUrl?.trim() ?? '';
    final key = resolved.cacheKey?.trim() ?? '';
    if (url.isNotEmpty && key.isNotEmpty) {
      return NoaAvatar(
        url: url,
        cacheKey: key,
        size: avatarSize,
        fit: BoxFit.contain,
      );
    }
    // URL still resolving, or hatched-no-URL — loader, never embryo.
    return NoaAvatarLoader(width: avatarSize, height: avatarSize);
  }

  Widget _buildFallbackAvatar(double size) {
    return Image.asset(
      'assets/images/embryo/stage_0.png',
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
      errorBuilder: (_, _, _) => Icon(
        Icons.person,
        size: size * 0.6,
        color: AppColors.textSecondary(context),
      ),
    );
  }

  // _buildInfoCard renders the content inside the floating white card:
  // name, level and the relationship action (Challenge, Connect, ...).
  Widget _buildInfoCard({
    required double nameFontSize,
    required double levelFontSize,
    required double buttonHeight,
    required double buttonFontSize,
    required double rowGap,
    required double sectionGap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                UserProfileDetail.displayNameFrom(_profileData.name),
                style: WorldTheme.friendProfileName(
                  context,
                  fontSize: _nameFontSizeFor(
                    UserProfileDetail.displayNameFrom(_profileData.name),
                    nameFontSize,
                  ),
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (_hasSocialMenu) const SizedBox(width: 8),
            if (_hasSocialMenu)
              GestureDetector(
                key: _socialMenuKey,
                onTap: _loading ? null : () => _showSocialMenu(context),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _squareDot(),
                      const SizedBox(width: 5),
                      _squareDot(),
                      const SizedBox(width: 5),
                      _squareDot(),
                    ],
                  ),
                ),
              ),
          ],
        ),
        if (_profileData.npc?.npcCreatorId case final creatorId?)
          NpcCreatorLine(
            creatorId: creatorId,
            fontSize: levelFontSize,
            topGap: rowGap,
          ),
        if (!_profileData.isNpc) ...[
          SizedBox(height: rowGap),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _isFriend
                            ? (_profileData.level != null &&
                                      _profileData.level! > 0
                                  ? 'Lv ${_profileData.level!.toString().padLeft(2, '0')}'
                                  : (_statsLoading ? 'Lv …' : 'Lv 00'))
                            : 'Lv ??',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: WorldTheme.friendProfileLevel(
                          context,
                          fontSize: levelFontSize,
                        ),
                      ),
                    ),
                    // Game features off: their level still shows, tagged.
                    if (!_gameOn) ...[
                      const SizedBox(width: 6),
                      const GameOffBadge(),
                    ],
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isFriend && widget.onMessage != null)
                    _messageButton(buttonFontSize),
                  if (_isFriend && widget.onMessage != null && _wave != null)
                    const SizedBox(width: 8),
                  if (_wave != null)
                    ProfileWaveButton(
                      key: ValueKey('wave_${_profileData.userId}'),
                      userId: _profileData.userId,
                      wave: _wave!,
                      fontSize: buttonFontSize,
                    ),
                ],
              ),
            ],
          ),
        ],
        SizedBox(height: sectionGap),
        _buildActionButton(
          buttonHeight: buttonHeight,
          buttonFontSize: buttonFontSize,
        ),
      ],
    );
  }

  /// The name is the card's headline and must read in full: long NPC names
  /// ("The Catastrophe Enthusiast") step the pixel font down so they wrap
  /// onto 2–3 lines instead of ending in "…".
  double _nameFontSizeFor(String name, double base) {
    final length = name.characters.length;
    if (length <= 14) {
      return base;
    }
    if (length <= 22) {
      return base * 0.8;
    }
    return base * 0.66;
  }

  bool get _isFriend => _rel == FriendRequestStatus.friends;

  /// Game features on (profile `gameMode`). Read during build only.
  bool get _gameOn =>
      ref.watch(appStateManagerProvider.select((s) => s.gameMode));

  FriendLastChallengePreview? get _incomingPreview {
    return _profileData.lastChallenge;
  }

  String? get _incomingChallengeId {
    return _incomingPreview?.challengeId ?? _profileData.incomingChallengeId;
  }

  String? get _incomingChallengeText {
    return _incomingPreview?.displayText ?? _profileData.incomingChallengeText;
  }

  /// A built-in NPC has nothing in the ⋯ menu (no Report), so no button.
  bool get _hasSocialMenu =>
      !_profileData.isNpc || (_profileData.npc?.isUserCreatedNpc ?? false);

  void _showSocialMenu(BuildContext context) {
    final box = _socialMenuKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) {
      return;
    }

    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final anchor = Offset(
      topLeft.dx + box.size.width,
      topLeft.dy + box.size.height,
    );

    HapticFeedback.mediumImpact();

    final items = <BaseContextMenuEntry>[
      // Built-in NPCs are not user content and the server refuses their
      // reports; only a player-made one can be reported.
      if (_profileData.npc?.isUserCreatedNpc ?? false)
        BaseContextMenuItem(
          label: 'Report',
          icon: Icons.flag_outlined,
          onTap: () => unawaited(_reportNpc()),
        ),
      if (_isFriend && !_profileData.isNpc)
        BaseContextMenuItem(
          label: 'Remove',
          icon: Icons.person_remove_outlined,
          isDestructive: true,
          onTap: () => _runFriendAction('remove'),
        ),
      if (!_profileData.isNpc) ...[
        BaseContextMenuItem(
          label: 'Report',
          icon: Icons.flag_outlined,
          onTap: () => _runFriendAction('report'),
        ),
        BaseContextMenuItem(
          label: 'Block',
          icon: Icons.block,
          isDestructive: true,
          onTap: () => _runFriendAction('block'),
        ),
      ],
    ];

    BaseContextMenu.show(context: context, position: anchor, items: items);
  }

  Future<void> _runFriendAction(String action) async {
    ReportDialogResult? report;
    if (action == 'report') {
      report = await ReportDialog.show(context, title: 'Report user');
      if (report == null) {
        return;
      }
    }

    if (!mounted) {
      return;
    }

    setState(() => _loading = true);
    try {
      final userId = _profileData.userId;
      switch (action) {
        case 'report':
          await ref
              .read(safetyServiceProvider)
              .reportUser(
                userId: userId,
                reason: report!.reason,
                note: report.note,
                snapshot: ReportSnapshot(
                  name: _profileData.name,
                  text: _profileData.quote,
                  imageUrl: _profileData.avatarUrl,
                ),
              );
        case 'block':
          await ref.read(safetyServiceProvider).block(userId);
        default:
          await ref.read(friendServiceProvider).friendAction(userId, action);
      }
      // Block and remove end the friendship (and pending requests) on the
      // server; a report leaves the relationship as it is.
      if (action != 'report') {
        FriendRelationshipApplier.apply(
          ref,
          userId: userId,
          status: FriendRequestStatus.none,
          clearRequestId: true,
        );
      }
      if (mounted) {
        showToast(
          action == 'remove'
              ? 'Removed from friends'
              : action == 'block'
              ? 'User blocked'
              : 'Report submitted',
          context,
          kind: AppToastKind.success,
        );
        await _dismiss();
      }
    } catch (e) {
      _log.warning('friendAction $action failed: $e');
      if (mounted) {
        showToast(
          action == 'report'
              ? reportFailureMessage(e)
              : 'Could not complete action: $e',
          context,
          kind: AppToastKind.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  /// A single square pixel dot for the three-dot menu row.
  Widget _squareDot() {
    return Container(
      width: 8,
      height: 8,
      decoration: const BoxDecoration(
        color: Colors.black,
        // No borderRadius — hard square corners, pixel-art style.
      ),
    );
  }

  String _openChallengeLabel() {
    final raw = _profileData.lastChallengeDataRaw;
    final type = raw != null
        ? gameFcmType(
            flattenInAppNotificationEnvelope(Map<String, dynamic>.from(raw)),
          )
        : null;
    return switch (type) {
      'challenge_turn' => 'Continue Match',
      'challenge_accepted' => 'View Match',
      'challenge_result' => 'View Result',
      _ => 'Open Challenge',
    };
  }

  /// 💬 Message: the same compact pill as Wave, beside it.
  Widget _messageButton(double fontSize) {
    return Semantics(
      button: true,
      label: 'Message ${_profileData.name}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onMessage?.call(_profileData),
        child: Container(
          // 44 px tall hit area around a compact pill.
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: WorldTheme.profileButtonPrimary,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              '💬 Message',
              maxLines: 1,
              style: WorldTheme.friendProfileButtonLabel(
                context,
                fontSize: fontSize,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton({
    required double buttonHeight,
    required double buttonFontSize,
  }) {
    if (_profileData.isNpc) {
      return _npcTalkButton(
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      );
    }
    if (_cardMode == _ProfileCardMode.requestSent) {
      return _cancelRequestButton(
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      );
    }

    // Game features off: no match to open; Challenge stays and, tapped,
    // offers to turn game features back on.
    if (!_gameOn && _rel == FriendRequestStatus.friends) {
      return _pillButton(
        label: 'Challenge',
        onTap: () => ensureGameModeForFeature(ref.read),
        color: WorldTheme.profileButtonDisabled,
        icon: Icons.lock_outline,
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      );
    }

    // Per-viewer PvP state wins over stats `lastChallengeData` (friends only).
    final relation = ref.watch(
      pvpRelationsProvider.select((m) => m[_profileData.userId]),
    );
    if (relation != null && _rel == FriendRequestStatus.friends) {
      if (relation.isWaiting) {
        return _buildPvpWaitingButton(
          awaitingName: relation.awaitingName,
          // Their 30 s answer clock, when the quiz put them on it.
          clock: relation.clock?.isFor(_profileData.userId) == true
              ? relation.clock
              : null,
          buttonHeight: buttonHeight,
          buttonFontSize: buttonFontSize,
        );
      }
      if (relation.isActionable &&
          (relation.challengeId?.isNotEmpty ?? false)) {
        return _buildOpenChallengeButton(
          label: switch (relation.state) {
            PvpRelationState.yourTurn => 'Continue Match',
            PvpRelationState.resultUnseen => 'See Result',
            _ => 'Open Challenge',
          },
          buttonHeight: buttonHeight,
          buttonFontSize: buttonFontSize,
        );
      }
    }

    // Active PvP state from stats `lastChallengeData` (friends only).
    if (relation?.state != PvpRelationState.none &&
        _hasIncomingPvpChallenge &&
        _rel == FriendRequestStatus.friends) {
      return _buildOpenChallengeButton(
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      );
    }

    return switch (_rel) {
      FriendRequestStatus.friends => _pillButton(
        label: 'Challenge',
        onTap: () async {
          final allowed = await ref.ensureGenesisCompletedForFeature();
          if (!allowed) {
            return;
          }
          await _ctrl.reverse();
          widget.onChallenge();
        },
        color: WorldTheme.profileButtonPrimary,
        icon: Icons.sports_kabaddi,
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      ),
      FriendRequestStatus.none => _pillButton(
        label: _loading ? 'Sending…' : 'Connect',
        onTap: _loading ? null : _handleConnect,
        color: WorldTheme.profileButtonPrimary,
        icon: Icons.person_add,
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      ),
      FriendRequestStatus.pendingReceived => _buildFriendRequestButtons(
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      ),
      FriendRequestStatus.pendingSent => _cancelRequestButton(
        buttonHeight: buttonHeight,
        buttonFontSize: buttonFontSize,
      ),
    };
  }

  /// Request sent and still pending: the sender can take it back.
  Widget _cancelRequestButton({
    required double buttonHeight,
    required double buttonFontSize,
  }) {
    return _pillButton(
      label: _loading ? 'Cancelling…' : 'Cancel Request',
      onTap: _loading ? null : _handleCancelFriendRequest,
      color: WorldTheme.profileButtonDisabled,
      buttonHeight: buttonHeight,
      buttonFontSize: buttonFontSize,
    );
  }

  Widget _buildFriendRequestButtons({
    required double buttonHeight,
    required double buttonFontSize,
  }) {
    return Row(
      children: [
        Expanded(
          child: _pillButton(
            label: _loading ? '…' : 'Reject',
            onTap: _loading ? null : _handleRejectFriendRequest,
            color: WorldTheme.profileReject,
            buttonHeight: buttonHeight,
            buttonFontSize: buttonFontSize,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _pillButton(
            label: _loading ? 'Accepting…' : 'Accept',
            onTap: _loading ? null : _handleAcceptFriendRequest,
            color: WorldTheme.profileAccept,
            icon: Icons.check,
            buttonHeight: buttonHeight,
            buttonFontSize: buttonFontSize,
          ),
        ),
      ],
    );
  }

  /// The other player must move: no action, just who we are waiting on.
  /// With [clock] running, their countdown replaces the "you'll be
  /// notified" line.
  Widget _buildPvpWaitingButton({
    required String? awaitingName,
    required double buttonHeight,
    required double buttonFontSize,
    PvpAnswerClock? clock,
  }) {
    final name = awaitingName?.trim().isNotEmpty == true
        ? awaitingName!.trim()
        : _profileData.name;
    final quoteStyle = WorldTheme.friendProfileChallengeQuote(
      context,
      fontSize: (buttonFontSize * 0.8).clamp(8.0, 11.0),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: WorldTheme.profileChallengeQuoteBg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: clock != null
              ? PvpAnswerClockView(
                  clock: clock,
                  label: InteractionConstants.pvpClockAnsweringText(name),
                  labelStyle: quoteStyle,
                  timeStyle: quoteStyle.copyWith(
                    fontSize: (buttonFontSize * 1.4).clamp(14.0, 20.0),
                    fontWeight: FontWeight.w700,
                  ),
                  // The server settles ~3 s after zero; if the result push
                  // did not land, one read shows it.
                  onExpired: () => Future<void>.delayed(
                    const Duration(seconds: 4),
                    () {
                      if (!mounted) {
                        return;
                      }
                      final now = ref.read(
                        pvpRelationsProvider,
                      )[_profileData.userId];
                      if (now != null && now.isWaiting && now.clock == clock) {
                        unawaited(_refreshPvpRelation());
                      }
                    },
                  ),
                )
              : Text(
                  InteractionConstants.waitingHint,
                  style: quoteStyle,
                  textAlign: TextAlign.center,
                ),
        ),
        _pillButton(
          label: InteractionConstants.waitingForOpponentTemplate.replaceFirst(
            '%1',
            name,
          ),
          onTap: null,
          color: WorldTheme.profileButtonDisabled,
          buttonHeight: buttonHeight,
          buttonFontSize: buttonFontSize,
        ),
      ],
    );
  }

  Widget _buildOpenChallengeButton({
    required double buttonHeight,
    required double buttonFontSize,
    String? label,
  }) {
    final raw = _profileData.lastChallengeDataRaw;
    final challengeText =
        _incomingChallengeText ??
        (PvpRelation.isPvpObject(raw)
            ? pvpString(raw!, 'challenge_text')
            : null);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (challengeText != null && challengeText.isNotEmpty)
          _infoPill(
            '"$challengeText"',
            buttonFontSize: buttonFontSize,
            bottomGap: true,
          ),
        _pillButton(
          label: _loading ? 'Opening…' : (label ?? _openChallengeLabel()),
          onTap: _loading
              ? null
              : () async {
                  setState(() => _loading = true);
                  final profile = _profileData;
                  await _dismiss();
                  await widget.onOpenChallenge(profile);
                },
          color: WorldTheme.profileButtonPrimary,
          icon: Icons.sports_kabaddi,
          buttonHeight: buttonHeight,
          buttonFontSize: buttonFontSize,
        ),
      ],
    );
  }

  // ── NPC card ─────────────────────────────────────────────────────────────

  /// Keeps the NPC card's Talk / distance current while it is open: the
  /// player walking, an invite arriving, or the marker changing (see
  /// [didUpdateWidget]) re-measure, at most every [_npcReachThrottle].
  void _watchNpcReach() {
    _scheduleNpcReachCheck();
    _npcLocationSub ??= ref.listenManual(
      mapUserLocationNotifierProvider,
      (_, _) => _scheduleNpcReachCheck(),
    );
    _npcInviteSub ??= ref.listenManual(
      notificationsListProvider.select((s) => s.items.length),
      (_, _) => _scheduleNpcReachCheck(),
    );
  }

  static const Duration _npcReachThrottle = Duration(seconds: 3);

  void _scheduleNpcReachCheck() {
    if (!_profileData.isNpc || _npcReachTimer?.isActive == true) {
      return;
    }
    final last = _npcLastReachCheck;
    final wait = last == null
        ? Duration.zero
        : _npcReachThrottle - DateTime.now().difference(last);
    _npcReachTimer = Timer(wait.isNegative ? Duration.zero : wait, () {
      unawaited(_checkNpcReach());
    });
  }

  /// Measures whether Talk can start now; shows "Walk N m closer" if not.
  Future<void> _checkNpcReach() async {
    final npc = _profileData.npc;
    if (npc == null) {
      return;
    }
    final run = ++_npcReachGeneration;
    _npcLastReachCheck = DateTime.now();
    final meters = await ref
        .read(mapMarkerUiProvider.notifier)
        .npcWalkCloserMeters(npc, reloadSavedInvites: !_npcReachChecked);
    if (!mounted ||
        run != _npcReachGeneration ||
        _profileData.npc?.userId != npc.userId) {
      return;
    }
    final hint = meters == null
        ? null
        : InteractionConstants.npcWalkCloserHint(meters);
    if (_npcReachChecked && hint == _npcWalkHint) {
      return;
    }
    setState(() {
      _npcReachChecked = true;
      _npcWalkHint = hint;
    });
  }

  /// Talk: the same start an NPC tap ran before the card. Closes the card
  /// once the encounter opens; out of reach, the card says how far.
  Future<void> _talkToNpc() async {
    final npc = _profileData.npc;
    if (npc == null || _loading) {
      return;
    }
    setState(() => _loading = true);
    final result = await ref.read(mapMarkerUiProvider.notifier).talkToNpc(npc);
    if (!mounted) {
      return;
    }
    // A newer distance check must not overwrite this answer.
    _npcReachGeneration++;
    setState(() {
      _loading = false;
      _npcReachChecked = true;
      _npcWalkHint = result.hint;
    });
    if (result.started) {
      await _dismiss();
    }
  }

  /// Out of reach: only the distance, in the challenge-text pill (no
  /// button). In reach or invited: Talk.
  Widget _npcTalkButton({
    required double buttonHeight,
    required double buttonFontSize,
  }) {
    // No Talk on an NPC the player made: the server refuses it (`own_npc`).
    final isOwn = ref.watch(
      myPlayerNpcsProvider.select(
        (v) => (v.value ?? const []).any(
          (n) => n.npcId.isNotEmpty && n.npcId == _profileData.userId,
        ),
      ),
    );
    if (isOwn) {
      return _infoPill('Your NPC', buttonFontSize: buttonFontSize);
    }
    final hint = _npcWalkHint;
    if (hint != null) {
      return _infoPill(hint, buttonFontSize: buttonFontSize);
    }
    // Just "Talk": the full name is the card's headline right above.
    return _pillButton(
      label: _loading ? 'Starting…' : 'Talk',
      onTap: (_loading || !_npcReachChecked)
          ? null
          : () => unawaited(_talkToNpc()),
      color: _npcReachChecked
          ? WorldTheme.profileButtonPrimary
          : WorldTheme.profileButtonDisabled,
      icon: Icons.chat_bubble_outline,
      buttonHeight: buttonHeight,
      buttonFontSize: buttonFontSize,
    );
  }

  /// Light rounded line above (or instead of) the action button: a PvP
  /// challenge text or the NPC distance.
  Widget _infoPill(
    String text, {
    required double buttonFontSize,
    bool bottomGap = false,
  }) {
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: bottomGap ? 10 : 0),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: WorldTheme.profileChallengeQuoteBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: WorldTheme.friendProfileChallengeQuote(
          context,
          fontSize: (buttonFontSize * 0.8).clamp(8.0, 11.0),
        ),
        textAlign: TextAlign.center,
      ),
    );
  }

  Future<void> _reportNpc() async {
    final npc = _profileData.npc;
    if (npc == null) {
      return;
    }
    final report = await ReportDialog.show(context, title: 'Report character');
    if (report == null || !mounted) {
      return;
    }
    setState(() => _loading = true);
    try {
      await ref
          .read(safetyServiceProvider)
          .reportNpc(
            npcId: npc.userId,
            reason: report.reason,
            note: report.note,
            snapshot: ReportSnapshot(
              name: _profileData.name,
              text: npc.profileSlug,
              imageUrl: _profileData.avatarUrl,
            ),
          );
      if (mounted) {
        showToast('Report sent', context, kind: AppToastKind.success);
        await _dismiss();
      }
    } catch (e) {
      _log.warning('report NPC ${npc.userId} failed: $e');
      if (mounted) {
        showToast(
          reportFailureMessage(e, target: ReportTargetType.npc),
          context,
          kind: AppToastKind.error,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _pillButton({
    required String label,
    required VoidCallback? onTap,
    required Color color,
    required double buttonHeight,
    required double buttonFontSize,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: buttonHeight,
        decoration: BoxDecoration(
          color: onTap == null ? color.withValues(alpha: 0.5) : color,
          borderRadius: BorderRadius.circular(buttonHeight / 2),
        ),
        // Side padding + Flexible: a long NPC name ("Talk to The Catastrophe
        // Enthusiast") ends in "…" inside the pill instead of running off it.
        padding: EdgeInsets.symmetric(horizontal: buttonHeight / 2),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.white, size: buttonFontSize + 4),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: WorldTheme.friendProfileButtonLabel(
                    context,
                    fontSize: buttonFontSize,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
