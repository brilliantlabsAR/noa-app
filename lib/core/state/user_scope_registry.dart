import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/world/providers/friends_list_provider.dart';
import 'package:noa/features/billing/providers/app_store_billing_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/providers/transcription_providers.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/advice/providers/advice_approval_provider.dart';
import 'package:noa/features/advice/providers/advice_summary_provider.dart';
import 'package:noa/features/connections/providers/story_connection_provider.dart';
import 'package:noa/features/daily_chapter/providers/world_chapter_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/shadow/providers/shadow_npc_provider.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/game_open_state_sync.dart';
import 'package:noa/features/game/providers/pvp_realtime_bridge.dart';
import 'package:noa/features/messaging/providers/messaging_session_host.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/providers/notifications_session_host.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/onboarding/providers/genesis_hatch_nudge_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/prefs/providers/pref_catalog_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/programs/notifications/program_node_execution_handler.dart';
import 'package:noa/features/programs/providers/category_expansion_provider.dart';
import 'package:noa/features/programs/providers/pending_programs_provider.dart';
import 'package:noa/features/programs/providers/program_chat_provider.dart';
import 'package:noa/features/programs/providers/program_likes_provider.dart';
import 'package:noa/features/programs/providers/program_nodes_provider.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/providers/program_run_status_provider.dart';
import 'package:noa/features/programs/providers/programs_catalog_loader.dart';
import 'package:noa/features/programs/providers/programs_session_host.dart';
import 'package:noa/features/programs/providers/published_programs_provider.dart';
import 'package:noa/features/programs/providers/user_expansion_preferences_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_enrollment_gate_provider.dart';
import 'package:noa/features/speaker_id/providers/speaker_id_provider.dart';
import 'package:noa/features/world/providers/global_self_pin_latch_provider.dart';
import 'package:noa/features/world/providers/map_friends_provider.dart';
import 'package:noa/features/world/providers/map_marker_ui_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/map_self_pin_providers.dart';
import 'package:noa/features/world/providers/users_discover_provider.dart';
import 'package:noa/providers/agent_speaking_provider.dart';
import 'package:noa/providers/quota_provider.dart';
import 'package:noa/services/messaging/app_message_deduper.dart';
import 'package:noa/features/safety/providers/safety_provider.dart';
import 'package:noa/features/world/providers/friend_extras_provider.dart';
import 'package:noa/features/posts/providers/dm_providers.dart';
import 'package:noa/features/posts/providers/post_thread_provider.dart';
import 'package:noa/features/posts/providers/posts_grid_provider.dart';
import 'package:noa/features/posts/providers/posts_compose_controller.dart';
import 'package:noa/features/posts/providers/posts_lists_controller.dart';
import 'package:noa/features/posts/providers/posts_me_provider.dart';
import 'package:noa/features/posts/providers/posts_portraits_provider.dart';
import 'package:noa/features/posts/providers/posts_talk_controller.dart';
import 'package:noa/features/posts/providers/posts_halo_cards_provider.dart';
import 'package:noa/services/messaging/app_message_router.dart';
import 'package:noa/services/realtime/realtime_connection_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

// ─────────────────────────────────────────────────────────────────────────────
// UserScopeRegistry
//
// The SINGLE source of truth for every Riverpod provider that holds
// per-user state and must be torn down when the active user changes.
//
// Why this exists
// ───────────────
// Riverpod's ideal solution for per-user state is a nested ProviderScope
// keyed by userId — when the key changes Flutter disposes the scope
// automatically.  Retrofitting that pattern to a large existing app
// requires tagging every provider with `dependencies: [...]`, which is a
// substantial refactor.
//
// This registry gives us the same guarantee with zero architectural change:
//   • One place to look when asking "what gets reset on logout?"
//   • One method call in logout() instead of a growing, forgettable list.
//   • Adding a new user-scoped provider = ONE line in this file.
//
// How to add a new provider
// ─────────────────────────
// 1. Import it above.
// 2. Add it to _userScopedProviders below — that's it.
//
// Guidelines for what belongs here
// ─────────────────────────────────
// ADD  : any keepAlive provider that caches user-specific data
//        (notifications, profile, stats, chat, game state, friend map …)
// SKIP : infrastructure providers that are truly session-independent
//        (BT stack, audio output hardware, FCM token registration,
//         connectivity monitor, platform-capability flags …)
// ─────────────────────────────────────────────────────────────────────────────

// Providers are runtime singletons — they cannot be `const`.
// Using a getter instead of a top-level variable keeps this a pure
// function with no side-effect on import.
List<ProviderOrFamily> get _userScopedProviders => [
  // ── Notification system ─────────────────────────────────────────────────
  locallyDismissedNotificationsProvider, // optimistic dismiss set
  notificationsListProvider,
  notificationsSessionHostProvider,
  messagingSessionHostProvider,
  appMessageDeduperProvider,
  appMessageRouterProvider,
  realtimeConnectionServiceProvider,
  programNodeExecutionCoordinatorProvider,

  // ── User account & profile ───────────────────────────────────────────────
  userInfoProvider,
  currentUserIdProvider,
  currentUserDisplayNameProvider,
  currentUserEmailProvider,
  currentUserAvatarUrlProvider,
  profileProvider,
  userIdProvider,

  // ── Tune pref catalog (agents, languages, voices) ─────────────────────────
  prefCatalogProvider,

  // ── Chat & AI ────────────────────────────────────────────────────────────
  chatOverlayNotifierProvider,
  transcriptionUiStateProvider,
  transcriptionIndexProvider,
  transcriptionSessionProvider,
  quotaNotifierProvider,
  savedRealtimeVoiceKeyKindProvider,
  // User A's plan and App Store account token must not show for User B.
  noaEntitlementNotifierProvider,

  // ── Programs (catalog, editor cache, likes) ──────────────────────────────
  programsNotifierProvider,
  // User A's last run (and its error text) must not show for User B.
  programRunStatusProvider,
  programsCatalogLoaderProvider,
  programsSessionHostProvider,
  programNodesNotifierProvider,
  publishedProgramsCatalogProvider,
  programChatContextProvider,
  programLikeProvider,
  categoryExpansionNotifierProvider,
  userExpansionPreferencesNotifierProvider,

  // ── Game / social ────────────────────────────────────────────────────────
  encounterControllerProvider,
  pvpRealtimeBridgeProvider,
  gameOpenStateSyncProvider,
  challengeWizardProvider,
  pendingProgramsBridgeProvider,
  pendingProgramsNotifierProvider,
  // Rebuilds from the on-device pending record, which logout() clears first.
  evolutionNotifierProvider,
  // User A's name prompt (and "already asked this run") must not carry over.
  namePromptNotifierProvider,
  // User A's shadow, advice ask, connection or chapter (and what was already
  // shown this run) must not carry over to User B.
  npcTalkProvider,
  shadowNpcProvider,
  adviceApprovalProvider,
  adviceSummaryProvider,
  storyConnectionsProvider,
  storyConnectionListProvider,
  worldChapterProvider,

  // ── World / friends ──────────────────────────────────────────────────────
  usersDiscoverProvider,
  mapPresenceProvider,
  mapMarkerUiProvider,
  friendRelationshipOverridesProvider,
  friendChallengeOverridesProvider,
  pvpRelationsProvider,
  // User A's blocks / reported NPCs + programs must not hide for User B.
  safetyProvider,
  friendExtrasProvider,
  // Posts & Chat: User A's posts status, map bubbles, open thread and
  // chats must not show for User B.
  postsMeProvider,
  postsGridProvider,
  postThreadProvider,
  dmThreadsProvider,
  dmChatProvider,
  postsTalkControllerProvider,
  postsComposeControllerProvider,
  postsListsControllerProvider,
  postsPortraitsProvider,
  // Queued Halo cards are User A's DMs and replies.
  postsHaloCardsProvider,
  // Self-pin ownership flags + Global latch hold User A's pin/coords —
  // User B must re-derive them from their own map session.
  mapPinSelfOnMapProvider,
  nativeSelfPinPaintedProvider,
  globalSelfPinLatchProvider,

  // ── XP / stats ───────────────────────────────────────────────────────────
  friendsListProvider,

  // ── Avatar ───────────────────────────────────────────────────────────────
  cachedAvatarBytesProvider,
  cachedHappyBurstAvatarBytesProvider,
  currentUserAvatarNotifierProvider,

  // ── Misc user-scoped state ───────────────────────────────────────────────
  agentSpeakingProvider,
  permissionConsentNotifierProvider, // in-app toggle sheet must reset per user
  // ── Voice profile ────────────────────────────────────────────────────────
  // User B must enroll their own voice: an enrolled latch left over from
  // User A skipped setup straight to Genesis on a shared phone.
  speakerIdNotifierProvider,
  speakerEnrollmentGateProvider,

  // A's "time to hatch" nudge must not float over B's embryo.
  genesisHatchNudgeProvider,
];

// ─────────────────────────────────────────────────────────────────────────────
// Public API
// ─────────────────────────────────────────────────────────────────────────────

/// Test-only view of the registry so regressions (a provider dropped from the
/// logout sweep) fail a unit test instead of leaking User A state to User B.
@visibleForTesting
List<ProviderOrFamily> get userScopedProvidersForTest => _userScopedProviders;

/// Invalidates every user-scoped provider in one atomic sweep.
///
/// Call this from [AppStateManager.logout] (and nowhere else).
/// All [keepAlive] providers in [_userScopedProviders] will restart fresh
/// the next time they are accessed, ensuring User B never sees User A's data.
///
/// Note: [hatchingStateProvider] is handled separately in logout() because
/// it needs a method call ([.reset()]) rather than a plain invalidate.
void invalidateUserScope(Ref ref) {
  for (final provider in _userScopedProviders) {
    ref.invalidate(provider);
  }
}
