import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/notifications_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/posts/providers/posts_live_events.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/messaging/friend_activity_alert.dart';
import 'package:noa/services/messaging/gifted_player_npc.dart';
import 'package:noa/features/game/providers/non_combat_pve_session_service.dart';
import 'package:noa/features/avatar/genesis/genesis_feature_gate.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/core/utils/shell_tab_navigation.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/core/providers/router_provider.dart';
import 'package:noa/core/router/route_constants.dart';
import 'package:noa/core/router/router_config.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/avatar/providers/my_player_npcs_provider.dart';
import 'package:noa/features/avatar/services/growth_points_award_handler.dart';
import 'package:noa/features/avatar/services/halo_activity_signal_handler.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/evolution/services/evolution_fcm_payload.dart';
import 'package:noa/features/game/notifications/game_invite_halo_card.dart';
import 'package:noa/features/game/services/game_fcm_dispatcher.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/notifications/services/fcm_debug_logger.dart';
import 'package:noa/features/notifications/services/foreground_user_alert_banner.dart';
import 'package:noa/features/notifications/services/notification_handler_registry.dart';
import 'package:noa/features/notifications/services/notification_inbox_id.dart';
import 'package:noa/features/notifications/services/notification_parser.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/models/game/pvp_relation.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/advice/providers/advice_approval_provider.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/daily_chapter/providers/world_chapter_provider.dart';
import 'package:noa/features/circles/providers/circle_provider.dart';
import 'package:noa/features/month_recap/providers/month_recap_provider.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/features/programs/notifications/miniapp_webhook_handler.dart';
import 'package:noa/features/programs/notifications/program_node_execution_handler.dart';
import 'package:noa/features/programs/notifications/program_request_fcm_handler.dart';
import 'package:noa/features/programs/notifications/program_review_fcm_handler.dart';
import 'package:noa/features/programs/notifications/program_update_notification_handler.dart';
import 'package:noa/features/programs/utils/miniapp_review_fcm.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/services/friend_relationship_applier.dart';
import 'package:noa/features/world/utils/player_npc_pin_placement.dart';
import 'package:noa/models/records/notification.dart';
import 'package:noa/services/game/game_async_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/game/pve_game_inbox_payload.dart';
import 'package:noa/services/genesis/genesis_fcm_payload.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/services/messaging/app_message_parser.dart';
import 'package:noa/services/messaging/game_app_message.dart';
import 'package:noa/services/realtime/game_realtime_query_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_message_router.g.dart';

final _log = Logger('AppMessageRouter');

Future<void> _refreshProfileAfterGenesisHatch(Ref ref) async {
  try {
    final profile = await ref.read(profileProvider.notifier).reload();
    ref
        .read(chatOverlayNotifierProvider.notifier)
        .applyGenesisStatusFromProfile(profile);
  } catch (_) {}
}

/// Messages this app no longer handles that the server can still send to
/// older builds: Story Mode (`type: story_mode`) and leaderboard rank
/// changes. Dropped silently on every channel — no toast, no inbox row.
bool isRetiredAppMessage(AppMessage message) {
  return StoryFcmTypes.matches(message.type) ||
      message.type == FriendActivityFcmTypes.leaderboardRankChange;
}

/// Single dispatch entry for FCM foreground, WebSocket, and FCM tap payloads.
@Riverpod(keepAlive: true)
AppMessageRouter appMessageRouter(Ref ref) {
  return AppMessageRouter(ref);
}

class AppMessageRouter {
  AppMessageRouter(this._ref);

  final Ref _ref;

  ProgramRequestFcmHandler? _programRequestHandler;
  ProgramReviewFcmHandler? _programReviewHandler;
  ProgramNodeExecutionHandler? _programNodeHandler;
  MiniappWebhookHandler? _miniappWebhookHandler;

  ProgramRequestFcmHandler get _programs =>
      _programRequestHandler ??= ProgramRequestFcmHandler(_ref);

  ProgramReviewFcmHandler get _programReview =>
      _programReviewHandler ??= ProgramReviewFcmHandler(_ref);

  ProgramNodeExecutionHandler get _programNode =>
      _programNodeHandler ??= ProgramNodeExecutionHandler(_ref);

  MiniappWebhookHandler get _miniappWebhook =>
      _miniappWebhookHandler ??= MiniappWebhookHandler(_ref);

  /// Routes a normalized [message]. Returns false when deduped.
  ///
  /// [AppMessageChannel.fcmTap] always proceeds (user intent to resume a flow)
  /// even if the same event already arrived via WS/FCM data. Handlers remain
  /// idempotent. WS↔FCM dual-publish still dedupes on the data path.
  Future<bool> route(AppMessage message) async {
    final isTap = message.channel == AppMessageChannel.fcmTap;
    // A push can reach a signed-out device; the socket cannot.
    if (message.channel != AppMessageChannel.websocket) {
      if (isTap) {
        await _waitForNavigatorContext();
      }
      if (!_ref.read(appStateManagerProvider).isLoggedIn) {
        _log.info(
          'Ignoring ${message.channel.name} type=${message.type} — signed out',
        );
        return false;
      }
    }
    if (!isTap) {
      final deduper = _ref.read(appMessageDeduperProvider);
      if (!deduper.shouldProcess(message)) {
        return false;
      }
    }

    _log.fine(
      'Routing ${message.channel.name} type=${message.type} '
      'category=${message.category}',
    );

    if (isTap) {
      await _routeTap(message);
      return true;
    }

    await _routeDataMessage(message);
    return true;
  }

  /// Game features off (profile `gameMode`): game messages are dropped on
  /// every channel, like retired ones.
  bool _droppedForGameOff(AppMessage message) {
    if (!isGameAppMessage(message) ||
        _ref.read(appStateManagerProvider).gameMode) {
      return false;
    }
    _log.fine('Dropping ${message.type}: game features off');
    return true;
  }

  Future<void> _routeTap(AppMessage message) async {
    if (isRetiredAppMessage(message) || _droppedForGameOff(message)) {
      return;
    }
    await _waitForNavigatorContext();
    // A tap takes the player to what it names; an open profile card or the
    // Settings sheet must not stay on top of it (the event would open
    // behind them, out of sight).
    _ref.read(mapMarkerUiProvider.notifier).closeProfile();
    if (_ref.read(settingsOverlayOpenProvider)) {
      await _ref.read(settingsOverlayOpenProvider.notifier).close();
    }
    final friendActivity = FriendActivityAlert.fromFlat(message.flat);
    if (friendActivity != null) {
      // The friend card / Attributes are drawn over Home.
      await ensureShellTab(_ref.read, ShellTab.home);
      _openFriendActivity(friendActivity, message.flat);
      return;
    }
    if (message.type == PlayerNpcFcmTypes.playerNpcCreatedForYou) {
      await ensureShellTab(_ref.read, ShellTab.home);
      await _startGiftedPlayerNpc(message);
      return;
    }
    // A tap payload may lack the category; another category's `dm` is not
    // ours.
    if (PostsFcmTypes.visible.contains(message.type) &&
        (message.category == null ||
            message.category == PostsFcmTypes.category)) {
      // A reply, the daily post or a DM: its thread / chat over the map.
      await ensureShellTab(_ref.read, ShellTab.home);
      openPostsFromTap(_ref, message.type, message.flat);
      return;
    }
    if (message.type == UserWaveFcmTypes.wave) {
      // "name says 👋": their card, where the same 👋 waves back.
      await ensureShellTab(_ref.read, ShellTab.home);
      _openWaver(message.flat);
      return;
    }
    if (message.type == AdviceFcmTypes.summary) {
      // The advice other players gave, told by the owner's freed shadow.
      await ensureShellTab(_ref.read, ShellTab.home);
      _ref.read(adviceSummaryProvider.notifier).openFromTap(message.flat);
      return;
    }
    if (message.type == AdviceFcmTypes.approval) {
      await ensureShellTab(_ref.read, ShellTab.home);
      await _ref
          .read(adviceApprovalProvider.notifier)
          .openFromTap(message.flat);
      return;
    }
    if (message.type == AdviceFcmTypes.read) {
      await ensureShellTab(_ref.read, ShellTab.home);
      _ref.read(adviceSummaryProvider.notifier).openReadNotice(message.flat);
      return;
    }
    if (message.type == AdviceFcmTypes.thanks) {
      await ensureShellTab(_ref.read, ShellTab.home);
      _ref.read(adviceSummaryProvider.notifier).openThanksNotice(message.flat);
      return;
    }
    if (message.type == WorldChapterFcmTypes.chapter) {
      // The daily world chapter, read aloud over the map.
      await ensureShellTab(_ref.read, ShellTab.home);
      await _ref.read(worldChapterProvider.notifier).openFromTap(message.flat);
      return;
    }
    if (message.type == MonthRecapFcmTypes.recap) {
      await ensureShellTab(_ref.read, ShellTab.home);
      await _ref.read(monthRecapProvider.notifier).openFromTap();
      return;
    }
    if (CircleFcmTypes.matches(message.type)) {
      // Told in the shared NPC talk overlay, over the map.
      await ensureShellTab(_ref.read, ShellTab.home);
      await _ref.read(circleProvider.notifier).openFromTap(message.type);
      return;
    }
    if (StoryConnectionFcmTypes.matches(message.type)) {
      // The freed NPC tells it in the shared NPC talk overlay (spoken).
      await ensureShellTab(_ref.read, ShellTab.home);
      await _ref
          .read(storyConnectionsProvider.notifier)
          .openFromTap(message.flat);
      return;
    }
    if (ShadowNpcFcmTypes.visible.contains(message.type)) {
      // The shadow (NPC talk overlay) and the freed NPC are both over the map.
      await ensureShellTab(_ref.read, ShellTab.home);
      final shadow = _ref.read(shadowNpcProvider.notifier);
      if (message.type == ShadowNpcFcmTypes.appeared) {
        shadow.openAppeared(message.flat);
      } else {
        await shadow.openFromTap();
      }
      return;
    }
    if (BillingFcmTypes.matches(
      type: message.type,
      category: message.category,
    )) {
      _refreshBillingPlan();
      if (_ref.read(noaPlanSummaryProvider) != null) {
        // Shows the plan and Apple's Manage Subscription.
        await _ref.read(goRouterProvider).push(RouteConstants.plans);
      }
      return;
    }
    if (_dispatchEvolution(message)) {
      // Push tap on either evolution type opens the overlay conversation,
      // drawn over Home.
      await ensureShellTab(_ref.read, ShellTab.home);
      _ref.read(evolutionNotifierProvider.notifier).startConversation();
      return;
    }
    final synth = notificationFromFcmData(
      data: message.raw,
      title: message.title,
      body: message.body,
      messageId: message.messageId,
    );
    FcmDebugLogger.logEvent(
      'TAP',
      'type=${synth.type.name} category=${synth.category.name} id=${synth.id}',
    );
    await _dispatchInboxNotification(synth);
  }

  /// Tap on a friend activity alert (push or toast): report the open, then
  /// show whose it is — the PvP winner's or the friend's card (Challenge is
  /// on it); with no one named, the player's own Attributes.
  void _openFriendActivity(
    FriendActivityAlert alert,
    Map<String, dynamic> flat,
  ) {
    unawaited(
      _ref
          .read(notificationsRepositoryProvider)
          .reportFriendActivityOpened(alert.id)
          .catchError((Object e) {
            _log.fine('friend activity opened report failed: $e');
          }),
    );
    final mapUi = _ref.read(mapMarkerUiProvider.notifier);
    final userId = alert.cardUserId;
    if (userId == null) {
      mapUi.openOwnAttributes();
      return;
    }
    final isWinner = alert.type == FriendActivityFcmTypes.pvpResult;
    mapUi.openFriendCard(
      userId: userId,
      name: pveString(flat, isWinner ? 'winner_name' : 'actor_name') ?? '',
      avatarUrl: pveString(
        flat,
        isWinner ? 'winner_avatar_url' : 'actor_avatar_url',
      ),
    );
  }

  /// Tap on a wave: the waver's card. A wave can come from a stranger, so
  /// the card opens on the relationship the push states (none when it does
  /// not say) and reloads the rest itself.
  void _openWaver(Map<String, dynamic> flat) {
    final user = pvpJsonObject(flat, 'user');
    if (user == null) {
      _log.warning('user_wave tap without user');
      return;
    }
    final waver = FriendSearchUser.fromJson(user);
    if (waver.userId.isEmpty) {
      _log.warning('user_wave tap without userId');
      return;
    }
    _ref
        .read(mapMarkerUiProvider.notifier)
        .openFriendCard(
          userId: waver.userId,
          name: waver.displayName,
          avatarUrl: waver.avatar,
          relationship: waver.relationship,
        );
  }

  /// Tap on "A new NPC for you": open its message encounter at once, the
  /// same start as the card's Talk, with no card first. Only this tap skips
  /// the card; finding the NPC on the map keeps card → Talk. The server
  /// still checks reach: a `too_far` refusal reopens the NPC's card with the
  /// distance (or shows the server's line when it is not on the map).
  Future<void> _startGiftedPlayerNpc(AppMessage message) async {
    final flat = message.flat;
    final slug = giftedPlayerNpcStartSlug(flat);
    if (slug == null) {
      _log.warning('player_npc_created_for_you tap without slug / npc_id');
      return;
    }
    if (_ref.read(encounterControllerProvider).status != EncounterStatus.idle) {
      _log.info('Gifted NPC tap — an encounter is already open, not starting');
      return;
    }
    if (!await ensureGenesisCompletedForFeature(_ref)) {
      return;
    }
    _log.info(
      'Gifted NPC tap — starting slug=$slug '
      'name=${pveString(flat, 'npc_name') ?? '-'}',
    );
    await _ref
        .read(nonCombatPveSessionServiceProvider)
        .startAndBegin(profileSlug: slug, notificationId: '');
  }

  Future<void> _routeDataMessage(AppMessage message) async {
    // Before the inbox mirror: retired types never become inbox rows, and
    // neither do game ones while game features are off.
    if (isRetiredAppMessage(message) || _droppedForGameOff(message)) {
      return;
    }
    // Before the inbox mirror: friend activity is a toast only (the push
    // twin is deduped on `data.id`), never an inbox row.
    if (FriendActivityFcmTypes.matches(
      type: message.type,
      category: message.category,
    )) {
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: a plan change refreshes the plan; visible
    // billing alerts show as a toast only, never an inbox row.
    if (BillingFcmTypes.matches(
      type: message.type,
      category: message.category,
    )) {
      _refreshBillingPlan();
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: a growth award only plays the "+XP" coin.
    if (GrowthPointsAwardHandler.tryHandle(_ref, message)) {
      return;
    }
    // Before the inbox mirror: shadow job results and the picture-ready note
    // are silent; the visible shadow pushes are stored server-side and only
    // toast here.
    if (ShadowNpcFcmTypes.matches(message.type)) {
      _dispatchShadow(message);
      return;
    }
    // Before the inbox mirror (and the game dispatcher, which has no use for
    // it): advice and daily chapter pushes are stored server-side and only
    // toast here.
    if (AdviceFcmTypes.all.contains(message.type) ||
        message.type == WorldChapterFcmTypes.chapter) {
      // The Play hub lists (and the dot on 👾) pick it up.
      if (message.type == AdviceFcmTypes.summary) {
        _ref.invalidate(adviceSummaryListProvider);
      } else if (message.type == WorldChapterFcmTypes.chapter) {
        _ref.invalidate(worldChapterLatestProvider);
      }
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    if (message.type == MonthRecapFcmTypes.recap) {
      _ref.invalidate(monthRecapLatestProvider);
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: Posts & Chat updates the map, the open
    // thread / chat and Halo; replies, DMs and the daily post also toast,
    // unless that thread / chat is already open.
    if (PostsFcmTypes.matches(type: message.type, category: message.category)) {
      final looking = applyPostsAppMessage(_ref, message.type, message.flat);
      if (!message.silent && !looking) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: a wave is a toast only.
    if (message.type == UserWaveFcmTypes.wave) {
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Circle pushes live in the Circle tab; here they only toast (tap
    // opens the NPC talk) and refresh the tab and its dot.
    if (CircleFcmTypes.matches(message.type)) {
      _ref.invalidate(circleBadgeProvider);
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: connection cards and messages are stored in
    // the server's list; here they only toast (tap opens the NPC talk).
    if (StoryConnectionFcmTypes.matches(message.type)) {
      _ref.invalidate(storyConnectionListProvider);
      if (message.type == StoryConnectionFcmTypes.message) {
        unawaited(
          _ref.read(storyConnectionsProvider.notifier).onMessage(message.flat),
        );
      }
      if (!message.silent) {
        _dispatchVisibleSideEffects(message, _envelopeForHandlers(message));
      }
      return;
    }
    // Before the inbox mirror: a map nudge is never an inbox row.
    if (message.type == RealtimeAppMessageTypes.mapUsersChanged) {
      await _ref
          .read(mapPresenceProvider.notifier)
          .handleMapUsersChanged(message);
      return;
    }
    final data = _envelopeForHandlers(message);
    final mirrored = _mirrorInboxFromMessage(message);

    if (_dispatchEvolution(message)) {
      return;
    }

    final programHandled = _dispatchProgramHandlers(message, data);

    if (_ref.read(gameRealtimeQueryServiceProvider).tryDeliver(message)) {
      return;
    }

    if (await _dispatchMapPresence(message)) {
      _applyMapSideEffects(data);
      return;
    }

    if (HaloActivitySignalHandler.tryHandle(_ref, message)) {
      return;
    }

    if (_dispatchSilentGenesis(message, data)) {
      _applyMapSideEffects(data);
      return;
    }

    final gameHandled = _dispatchGenesisAndGame(message, data);

    if (!message.silent) {
      _dispatchVisibleSideEffects(message, data);
    }
    final sideEffectsHandled = _applyMapSideEffects(data);

    if (!programHandled && !gameHandled && !sideEffectsHandled && !mirrored) {
      _log.warning(
        'Unhandled app message channel=${message.channel.name} '
        'type=${message.type} category=${message.category} '
        'silent=${message.silent}',
      );
    }
  }

  /// `evolution_questions_ready` / `evolution_complete` (WS + FCM + tap).
  ///
  /// Returns true when consumed by [EvolutionNotifier].
  bool _dispatchEvolution(AppMessage message) {
    final event = evolutionEventFromMessage(message);
    if (event == null) {
      return false;
    }
    _ref.read(evolutionNotifierProvider.notifier).handleEvent(event);
    return true;
  }

  /// Shadow NPC messages (WS + FCM data path).
  void _dispatchShadow(AppMessage message) {
    final data = _envelopeForHandlers(message);
    if (ShadowNpcFcmTypes.results.contains(message.type)) {
      final consumed = _ref
          .read(gameAsyncCoordinatorProvider.notifier)
          .deliverFromEvent(data);
      if (!consumed) {
        _log.info('${message.type} with nothing waiting (buffered)');
      }
      return;
    }
    if (message.type == ShadowNpcFcmTypes.pictureReady) {
      _ref.read(shadowNpcProvider.notifier).onPictureReady(message.flat);
      return;
    }
    _ref.read(shadowNpcProvider.notifier).handleVisibleMessage(message.type);
    if (!message.silent) {
      _dispatchVisibleSideEffects(message, data);
    }
  }

  /// Map WS presence batches — handled before genesis/game so markers update.
  ///
  /// Returns true when the message was fully consumed as map presence.
  Future<bool> _dispatchMapPresence(AppMessage message) async {
    final type = message.type;
    if (PlayerNpcFcmTypes.matches(type)) {
      await _handlePlayerNpcMessage(message);
      return true;
    }
    if (type == RealtimeAppMessageTypes.globalMapUsers) {
      await _ref
          .read(mapPresenceProvider.notifier)
          .handleGlobalMapUsers(message);
      return true;
    }
    if (type == RealtimeAppMessageTypes.npcDataAndNearbyUsersData) {
      await _ref
          .read(mapPresenceProvider.notifier)
          .handleLocalPlacements(message);
      return true;
    }
    return false;
  }

  Future<void> _handlePlayerNpcMessage(AppMessage message) async {
    final type = message.type;
    final name = playerNpcPinDisplayName(message.flat);
    // The Attributes "My NPCs" grid only re-reads when opened; a create adds
    // a pending row and pin-ready flips it to art, so re-read on both. No-op
    // when the grid is not on screen (autoDispose provider).
    _ref.invalidate(myPlayerNpcsProvider);
    if (type == PlayerNpcFcmTypes.playerNpcCreated) {
      // No toast: an older build's create; a freed shadow is told in its
      // own overlay.
      _log.info('player_npc_created name=${name.isEmpty ? '(none)' : name}');
      return;
    }
    if (type == PlayerNpcFcmTypes.playerNpcPinReady) {
      // Upsert placement into local MMKV (Home + Local). Do not wait for the
      // next update.users.list — pin_ready already carries the full row.
      try {
        await _ref
            .read(mapPresenceProvider.notifier)
            .handlePlayerNpcPinReady(message);
      } catch (e, st) {
        _log.warning('player_npc_pin_ready map upsert failed: $e', e, st);
      }
      // No toast: the only NPC this build makes is a freed shadow, which
      // is speaking in its overlay and announced by `shadow_npc_appeared`.
      _log.info('player_npc_pin_ready name=${name.isEmpty ? '(none)' : name}');
    }
  }

  /// Returns true when any program handler consumed the message.
  bool _dispatchProgramHandlers(AppMessage message, Map<String, dynamic> data) {
    var handled = false;
    if (message.type == RealtimeAppMessageTypes.miniappWebhookReceived) {
      _miniappWebhook.handle(message);
      handled = true;
    } else if (isMiniappJobFcm(data)) {
      _programs.handleFcmData(data);
      handled = true;
    }

    if (isMiniappReviewFcm(data)) {
      _programReview.handleFcmData(data);
      handled = true;
    }

    if (message.type == RealtimeAppMessageTypes.programNodeExecution) {
      _programNode.handle(data);
      handled = true;
    }
    return handled;
  }

  /// Silent genesis payloads short-circuit before game dispatch.
  ///
  /// Returns true when the message was fully handled as silent genesis.
  bool _dispatchSilentGenesis(AppMessage message, Map<String, dynamic> data) {
    if (!isGenesisCategoryFcm(data) || !message.silent) {
      return false;
    }

    final genesisType = genesisFcmType(data);
    if (genesisType != null &&
        GenesisFcmTypes.interactCompletionTypes.contains(genesisType)) {
      _ref.read(gameAsyncCoordinatorProvider.notifier).deliverFromEvent(data);
    }
    // The WS twin of the failure push arrives silent; without this the guide
    // never offers "Try again" and waits on "almost ready" for good.
    if (genesisType == GenesisFcmTypes.hatchFailed) {
      _notifyHatchFailed(message, data);
    }
    return true;
  }

  void _notifyHatchFailed(AppMessage message, Map<String, dynamic> data) {
    _ref
        .read(firstRunGuideProvider.notifier)
        .onHatchFailed(
          inboxNotificationId:
              inboxNotificationIdFromPayload(message.flat) ??
              inboxNotificationIdFromPayload(data),
          // `reason: character_refused`: the body says why; the player
          // changes answers before the next hatch.
          refusal:
              GenesisHatchRefusal.fromPush(message.flat, body: message.body) ??
              GenesisHatchRefusal.fromPush(data, body: message.body),
        );
  }

  /// Returns true when the message belongs to the genesis or game category.
  bool _dispatchGenesisAndGame(AppMessage message, Map<String, dynamic> data) {
    if (genesisFcmType(data) == GenesisFcmTypes.hatchCompleted) {
      _handleGenesisHatch(message, data);
    }
    if (genesisFcmType(data) == GenesisFcmTypes.hatchFailed) {
      _notifyHatchFailed(message, data);
    }

    final isGenesis = isGenesisCategoryFcm(data);
    if (isGenesis) {
      _ref.read(gameAsyncCoordinatorProvider.notifier).deliverFromEvent(data);
    }

    final isGame = isGameCategoryFcm(data);
    if (isGame) {
      _ref.read(gameFcmDispatcherProvider).handle(data);
    }
    return isGenesis || isGame;
  }

  void _handleGenesisHatch(AppMessage message, Map<String, dynamic> data) {
    final flat = message.flat;
    final meet = flat['system_response']?.toString().trim() ?? '';
    final scenario = flat['scenario']?.toString().trim();
    final inboxId =
        inboxNotificationIdFromPayload(flat) ??
        inboxNotificationIdFromPayload(data);
    _ref
        .read(chatOverlayNotifierProvider.notifier)
        .stageGenesisHatchPayload(
          meetSystemResponse: meet,
          nameScenario: scenario,
          inboxNotificationId: inboxId,
        );
    unawaited(_refreshProfileAfterGenesisHatch(_ref));
  }

  void _dispatchVisibleSideEffects(
    AppMessage message,
    Map<String, dynamic> data,
  ) {
    if (data['kind'] == 'program_update') {
      ProgramUpdateNotificationHandler.refreshProgramsCatalog(_ref);
    }

    if (isGenesisCategoryFcm(data) &&
        genesisFcmType(data) != GenesisFcmTypes.hatchCompleted &&
        genesisFcmType(data) != GenesisFcmTypes.hatchFailed) {
      _stageGenesisStepInboxId(message);
    }

    // WS user alerts when FCM push is missing (deduped against FCM twins).
    if (message.channel == AppMessageChannel.websocket) {
      unawaited(
        ForegroundUserAlertBanner.maybeShowFromWebsocket(
          message,
          overlay: OverlayAlertContext.read(_ref.read),
          onTap: () => unawaited(_routeToastTap(message.raw)),
        ),
      );
    }
  }

  /// A tapped in-app toast opens the event exactly like a banner tap.
  Future<void> _routeToastTap(Map<String, dynamic> raw) async {
    final tap = AppMessageParser.parseFromTapPayload(raw);
    if (tap == null) {
      return;
    }
    await route(tap);
  }

  void _stageGenesisStepInboxId(AppMessage message) {
    final stagedId =
        inboxNotificationIdFromPayload(flattenGameFcmData(message.raw)) ??
        inboxNotificationIdFromPayload(message.flat);
    _ref
        .read(chatOverlayNotifierProvider.notifier)
        .stageGenesisStepInboxNotificationId(stagedId);
  }

  Map<String, dynamic> _envelopeForHandlers(AppMessage message) {
    final envelope = Map<String, dynamic>.from(message.raw);
    // Keep raw invite types (`pve_start` / `non_combat`) so GameFcmDispatcher
    // does not treat flattened `pvc_challenge_received` as an auto-bootstrap.
    final typeForHandlers = _rawInviteType(message.raw) ?? message.type;
    envelope['type'] = typeForHandlers;
    if (message.category != null) {
      envelope['category'] = message.category;
    }
    final nested = envelope['data'];
    if (nested is Map) {
      final data = Map<String, dynamic>.from(nested.cast<String, dynamic>());
      data['type'] = typeForHandlers;
      envelope['data'] = data;
    }
    return envelope;
  }

  /// Invite type from the raw envelope before PvE alias rewrite in flatten.
  String? _rawInviteType(Map<String, dynamic> raw) {
    final top = raw['type']?.toString();
    if (isPveStartInviteType(top) || isNonCombatInviteType(top)) {
      return top;
    }
    final nested = raw['data'];
    if (nested is Map) {
      final nestedType = nested['type']?.toString();
      if (isPveStartInviteType(nestedType) ||
          isNonCombatInviteType(nestedType)) {
        return nestedType;
      }
    }
    return null;
  }

  /// Returns true when the message was upserted into the inbox.
  bool _mirrorInboxFromMessage(AppMessage message) {
    if (message.channel == AppMessageChannel.websocket &&
        message.raw['persist'] == false) {
      return false;
    }
    final data = message.raw;
    if (!shouldUpsertInboxFromFcm(data)) {
      return false;
    }
    final inbox = notificationFromFcmData(
      data: data,
      title: message.title,
      body: message.body,
      messageId: message.messageId,
    );
    _ref.read(notificationsListProvider.notifier).upsertFromFcm(inbox);
    _ref.read(challengeWizardProvider.notifier).onCreateChallengeInboxFcm(data);
    if (!message.silent) {
      GameInviteHaloCard.maybeShow(_ref, inbox);
    }
    return true;
  }

  /// Returns true when a friend, invite, or challenge side effect applied.
  bool _applyMapSideEffects(Map<String, dynamic> data) {
    var handled = false;
    if (isFriendFcm(data)) {
      _applyFriendFcmSideEffects(data);
      handled = true;
    }

    final flat = flattenNotificationFcmData(data);
    final inviteType = _rawInviteType(data) ?? flat['type'] as String?;
    // An NPC invite's map (!) comes with the server's own pin push.
    if (isPveStartInviteType(inviteType) || isNonCombatInviteType(inviteType)) {
      handled = true;
    }

    final rawCategory =
        flat['category'] as String? ?? data['category'] as String?;

    if (rawCategory == 'challenge') {
      handled = true;
      final challengerId = flat['challenger_id'] as String?;
      final challengeId = flat['challenge_id'] as String?;
      if (challengerId != null && challengeId != null) {
        final overrides = _ref.read(friendChallengeOverridesProvider.notifier);
        overrides.state = {...overrides.state, challengerId: challengeId};
      }
    } else if (rawCategory == 'challenge_accepted' ||
        rawCategory == 'challenge_declined' ||
        rawCategory == 'challenge_result') {
      handled = true;
      // The opponent is whichever participant is not me — on the challenger's
      // device `challenger_id` is self.
      final me = _ref.read(userIdProvider) ?? '';
      final challengerId = flat['challenger_id'] as String?;
      final defenderId = flat['defender_id'] as String?;
      final opponentId = challengerId != null && challengerId != me
          ? challengerId
          : defenderId;
      if (opponentId != null && opponentId != me) {
        final overrides = _ref.read(friendChallengeOverridesProvider.notifier);
        overrides.state = {...overrides.state, opponentId: null};
      }
    }

    if (_applyPvpRelationFromEvent(flat)) {
      handled = true;
    }
    return handled;
  }

  /// PvP events carry per-viewer turn fields: record who can act with that
  /// opponent (map `!` + friend card) and refresh map counts.
  bool _applyPvpRelationFromEvent(Map<String, dynamic> flat) {
    final type = flat['type'] as String?;
    if (type == null || !_pvpRelationEventTypes.contains(type)) {
      return false;
    }
    final me = _ref.read(userIdProvider) ?? '';
    var relation = PvpRelation.fromEvent(flat, viewerId: me, type: type);
    if (relation == null) {
      return _endPvpRelationByChallenge(flat, type);
    }
    // The player whose answer ended the match saw the result from that
    // answer; their own `challenge_result` push must not bring the badge back.
    if (relation.state == PvpRelationState.resultUnseen &&
        _ref
            .read(encounterControllerProvider.notifier)
            .isPvpResultSeenMarked(relation.challengeId)) {
      relation = relation.copyWith(state: PvpRelationState.none);
    }
    // A blocked opponent's match stays live on the server until it ends it;
    // its turns must not bring the `!` back here.
    if (_ref
        .read(safetyProvider)
        .blockedUserIds
        .contains(relation.opponentId)) {
      return true;
    }
    final relations = _ref.read(pvpRelationsProvider.notifier);
    final before = relations.state[relation.opponentId];
    // Seen on another device clears only that match's result, never a newer
    // match already live with the same opponent.
    if (type == GameFcmTypes.challengeResultSeen &&
        (before == null ||
            before.state != PvpRelationState.resultUnseen ||
            before.challengeId != relation.challengeId)) {
      return true;
    }
    applyPvpRelation(relations, relation);
    if (!relation.isActionable) {
      final overrides = _ref.read(friendChallengeOverridesProvider.notifier);
      if (overrides.state[relation.opponentId] != null) {
        overrides.state = {...overrides.state, relation.opponentId: null};
      }
    }
    // Local friend rows arrive as live server rows for both players; only
    // Global (no live rows) needs a fresh list — and only when the map `!`
    // for this opponent flips (each quiz round would otherwise re-ask).
    final after = relations.state[relation.opponentId];
    if ((before?.isActionable ?? false) != (after?.isActionable ?? false)) {
      unawaited(
        _ref.read(mapPresenceProvider.notifier).refreshGlobalAfterPvpEvent(),
      );
    }
    return true;
  }

  /// A match-ending event that names no players (`challenge_cancelled`
  /// with `reason: unavailable` after a block: the server leaves both ids
  /// out so the blocked side cannot tell). Clears whichever opponent's
  /// relation holds that `challenge_id`.
  bool _endPvpRelationByChallenge(Map<String, dynamic> flat, String type) {
    final challengeId = pvpString(flat, 'challenge_id') ?? '';
    final ends =
        type == GameFcmTypes.challengeCancelled ||
        type == GameFcmTypes.challengeExpired ||
        pvpString(flat, 'state') == 'none' ||
        pvpString(flat, 'phase') == 'over';
    if (challengeId.isEmpty || !ends) {
      return false;
    }
    final relations = _ref.read(pvpRelationsProvider.notifier);
    final match = relations.state.values
        .where(
          (r) =>
              r.challengeId == challengeId && r.state != PvpRelationState.none,
        )
        .firstOrNull;
    if (match == null) {
      return false;
    }
    _log.info('[PVP] $type for $challengeId (no player ids) — match ended');
    applyPvpRelation(
      relations,
      PvpRelation(
        opponentId: match.opponentId,
        state: PvpRelationState.none,
        challengeId: challengeId,
        sessionId: match.sessionId,
      ),
    );
    return true;
  }

  static const _pvpRelationEventTypes = {
    'challenge_created',
    'challenge_accepted',
    'challenge_turn',
    'challenge_declined',
    'challenge_result',
    GameFcmTypes.challengeRoundResolved,
    GameFcmTypes.challengeCancelled,
    GameFcmTypes.challengeExpired,
    GameFcmTypes.challengeResultSeen,
    GameFcmTypes.pvpActionComplete,
    GameFcmTypes.pvpBattleOver,
    GameFcmTypes.pvpChallengeAccepted,
    GameFcmTypes.pvpChallengeDecline,
  };

  void _applyFriendFcmSideEffects(Map<String, dynamic> data) {
    // Local MMKV/cache only — no GET /api/users/{id}/.
    FriendRelationshipApplier.applyFromPayload(_ref, data);
    _applyBlockFromPayload(data);
  }

  /// Block / unblock (either side) hides or shows that user on the map and
  /// in search on every device of the account.
  void _applyBlockFromPayload(Map<String, dynamic> data) {
    final type = notificationFcmType(data);
    if (type != InboxFcmTypes.userBlocked &&
        type != InboxFcmTypes.userUnblocked) {
      return;
    }
    final flat = flattenNotificationFcmData(data);
    final user = flat['user'];
    final row = user is Map ? user : const {};
    final userId = (row['userId'] ?? flat['userId'] ?? '').toString().trim();
    if (userId.isEmpty) {
      return;
    }
    // Decided by the event alone: on `user_unblocked`, requestStatus
    // "blocked" means the other user still blocks the caller.
    final safety = _ref.read(safetyProvider.notifier);
    if (type == InboxFcmTypes.userBlocked) {
      safety.markBlocked(userId);
      _ref
          .read(encounterControllerProvider.notifier)
          .endPvpWithBlockedUser(userId);
    } else {
      safety.markUnblocked(userId);
    }
  }

  Future<void> _dispatchInboxNotification(InboxNotification synth) async {
    await _waitForNavigatorContext();
    if (_opensOverHome(NotificationVariant.parse(synth))) {
      await ensureShellTab(_ref.read, ShellTab.home);
    }
    // Context is re-fetched after the wait; handlers also guard `mounted`.
    // ignore: use_build_context_synchronously
    final context = RouterConfig.rootNavigatorKey.currentContext;
    final ok = await _ref
        .read(notificationHandlerRegistryProvider)
        .dispatch(
          synth,
          context: (context != null && context.mounted) ? context : null,
        );
    if (!ok) {
      if (synth.category == NotificationCategory.social) {
        // Home hosts the notification stack / friend request UI.
        _navigateTo(RouteConstants.home);
      } else if (synth.category == NotificationCategory.programRun) {
        _navigateTo(RouteConstants.tools);
      }
    }
  }

  /// Poll until GoRouter has a mounted navigator (post-splash).
  Future<void> _waitForNavigatorContext({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final ctx = RouterConfig.rootNavigatorKey.currentContext;
    if (ctx != null && ctx.mounted) {
      return;
    }

    // Prefer waiting until services are ready first when still on splash.
    final status = _ref.read(appStateManagerProvider).serviceStatus;
    if (status != AppServiceStatus.ready && status != AppServiceStatus.error) {
      final readyDeadline = DateTime.now().add(timeout);
      while (DateTime.now().isBefore(readyDeadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        final next = _ref.read(appStateManagerProvider).serviceStatus;
        if (next == AppServiceStatus.ready || next == AppServiceStatus.error) {
          break;
        }
      }
    }

    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      final nextCtx = RouterConfig.rootNavigatorKey.currentContext;
      if (nextCtx != null && nextCtx.mounted) {
        // One frame for shell overlays to attach after leave-splash.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    _log.warning(
      'Navigator context not ready after ${timeout.inSeconds}s — '
      'dispatching tap without BuildContext',
    );
  }

  /// Tap handlers whose UI is drawn over Home (encounters, PvP, growth HUD,
  /// genesis). Mini-app, store, friend-request and device taps either pick
  /// their own tab or work on any tab, so they are left as they are.
  static bool _opensOverHome(NotificationVariant variant) {
    return variant is EncounterVariant ||
        variant is PvpSilentInboxVariant ||
        variant is ChallengeVariant ||
        variant is ChallengeAcceptedVariant ||
        variant is ChallengeTurnVariant ||
        variant is ChallengeResultVariant ||
        variant is GrowthPointsDailyVariant ||
        variant is GenesisHatchVariant;
  }

  void _refreshBillingPlan() {
    unawaited(_ref.read(noaEntitlementNotifierProvider.notifier).refresh());
  }

  void _navigateTo(String route) {
    final router = _ref.read(goRouterProvider);
    router.go(route);
  }
}
