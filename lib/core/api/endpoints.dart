/// REST API endpoint paths.
///
/// Grouped by domain to match URL structure.
/// All paths include the `/api` prefix.
class ApiEndpoints {
  ApiEndpoints._();

  // ─────────────────────────────────────────────────────────────────────────
  // Auth — Email OTP
  // ─────────────────────────────────────────────────────────────────────────

  /// Send OTP to email.
  /// POST {email, name?, username?} → 201 or 202 EmailOTPRequestResponse
  /// (202 when verifying will replace another active session).
  static const String emailLogin = '/api/auth/login/email/';

  /// Verify OTP and get tokens + profile.
  /// POST {email, otp} → 200 EmailOTPVerifyResponse
  static const String otpVerify = '/api/auth/otp/verify/';

  /// Email verification status for the authenticated user.
  /// GET → EmailVerificationStatusResponse
  static const String emailVerificationStatus =
      '/api/auth/email/verification/status/';

  /// Send email-verification OTP.
  /// POST {email} → 201 EmailVerificationRequestResponse
  static const String emailVerificationRequest =
      '/api/auth/email/verification/request/';

  /// Verify email-verification OTP and replace email.
  /// POST {email, otp|code} → 200 EmailVerificationVerifyResponse
  static const String emailVerificationVerify =
      '/api/auth/email/verification/verify/';

  // ─────────────────────────────────────────────────────────────────────────
  // Auth — OAuth
  // ─────────────────────────────────────────────────────────────────────────

  /// Google OAuth login.
  /// POST {idToken | id_token} → 200 EmailOTPVerifyResponse
  static const String loginGoogle = '/api/auth/login/google/';

  /// Apple OAuth login.
  /// POST {idToken | id_token, name?} → 200 EmailOTPVerifyResponse
  static const String loginApple = '/api/auth/login/apple/';

  // ─────────────────────────────────────────────────────────────────────────
  // Auth — Token / session
  // ─────────────────────────────────────────────────────────────────────────

  /// Logout and invalidate refresh token.
  /// POST {refresh, fcmToken?, deviceId?, logoutAll?}
  static const String authLogout = '/api/auth/logout/';

  // ─────────────────────────────────────────────────────────────────────────
  // LiveKit
  // ─────────────────────────────────────────────────────────────────────────

  /// POST {realtimeApiKey?} → LiveKitTokenResponse (JWT auth; no assistantSuffix from mobile)
  static const String livekitTokenGenerate = '/api/token/livekit/generate/';

  // ─────────────────────────────────────────────────────────────────────────
  // User Profile
  // ─────────────────────────────────────────────────────────────────────────

  /// GET/PATCH → UserProfileDetail
  static const String userProfile = '/api/users/me/';

  /// DELETE — permanently delete the authenticated user account.
  static const String userAccountDelete = '/api/users/me/';

  /// GET → today's total usage `{usage, exceeded, resets_at, updated_at}`.
  /// 503 `quota_unavailable` when the usage service cannot be read.
  static const String userQuota = '/api/users/me/quota/';

  /// GET → today's usage plus the share and counts per area
  /// (`{usage, exceeded, plan, unlimited, resets_at, updated_at, areas}`).
  /// 503 `quota_unavailable` like [userQuota]; 404 where not deployed yet.
  static const String userUsageToday = '/api/users/me/usage/today/';

  /// PATCH {step | userOnboardingStep} → onboarding progress
  static const String userProfileOnboarding = '/api/users/me/onboarding/';

  /// GET → sized pose URLs (happy_bust, win, lose, …)
  static const String userAvatarPoses = '/api/users/me/avatar-poses/';

  /// GET `?id=<userId>` → another player's poses, same shape as
  /// [userAvatarPoses]. NPCs have one image and no poses.
  static const String entityAvatarPoses = '/api/entity/avatar-poses/';

  // ─────────────────────────────────────────────────────────────────────────
  // Billing
  // ─────────────────────────────────────────────────────────────────────────

  // ─────────────────────────────────────────────────────────────────────────
  // Programs
  // ─────────────────────────────────────────────────────────────────────────

  static const String programs = '/api/programs/';

  /// Miniapp VibeCode: `GET` in-flight jobs, `POST` create (`programName`, `description`).
  static const String programRequestsList = '/api/programs/requests/';

  static String programDetail(String programId) => '/api/programs/$programId/';

  static String programSubmitPublish(String programId) =>
      '/api/programs/$programId/submit-publish/';

  static String programReviewPublish(String programId) =>
      '/api/programs/$programId/review-publish/';

  static String programDuplicate(String programId) =>
      '/api/programs/$programId/duplicate/';

  /// Install a published store listing into the authenticated user's library.
  static String programDownload(String programId) =>
      '/api/programs/$programId/download/';

  static String programVersion(String programId) =>
      '/api/programs/$programId/version/';

  static String programLike(String programId) =>
      '/api/programs/$programId/like/';

  static String programDelete(String programId) => '/api/programs/$programId/';

  static String programNodes(String programId) =>
      '/api/programs/$programId/nodes/';

  static String programNodeCreate(String programId) =>
      '/api/programs/$programId/nodes/';

  static String programNodeUpdate(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/';

  static String programNodeRetrieve(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/';

  static String programNodeDelete(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/';

  /// POST — node **update**-via-post (`program_node_update_via_post`).
  static String programNodePost(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/';

  /// POST — **execute** a single node server-side and return its generated
  /// output (`program_node_execute`).
  static String programNodeExecute(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/execute/';

  /// Live Translator: one finished sentence, translated with the stored
  /// node's target language.
  static String programNodeTranslate(String programId, String nodeId) =>
      '/api/programs/$programId/nodes/$nodeId/translate/';

  static String programConnections(String programId) =>
      '/api/programs/$programId/connections/';

  static String programConnectionDelete(
    String programId,
    String connectionId,
  ) => '/api/programs/$programId/connections/$connectionId/';

  static String programWebhooks(String programId) =>
      '/api/programs/$programId/webhooks/';

  static String programWebhookDetail(String programId, String webhookId) =>
      '/api/programs/$programId/webhooks/$webhookId/';

  /// POST multipart — MiniApp cloud STT when on-device Whisper cannot run.
  static const String programCloudStt = '/api/programs/cloud-stt/';

  /// POST JSON — MiniApp cloud TTS when on-device TTS cannot run.
  /// Response body is `audio/wav` bytes.
  static const String programCloudTts = '/api/programs/cloud-tts/';

  /// POST JSON — one end of a mini-app run (run-start / run-end), upserted
  /// on `executionId`. Best-effort telemetry for the run digest.
  static const String programExecutions = '/api/program-executions/';

  // ─────────────────────────────────────────────────────────────────────────
  // Notifications
  // ─────────────────────────────────────────────────────────────────────────

  /// GET paginated list.
  static const String notifications = '/api/notifications/';

  static String notificationMarkRead(String notificationId) =>
      '/api/notifications/$notificationId/read/';

  /// POST → 204 when a friend activity alert (`data.id`) is tapped. Calling
  /// it twice is fine; 404 when the id is not the caller's.
  static String friendActivityOpened(String alertId) =>
      '/api/notifications/friend-activity/${Uri.encodeComponent(alertId)}/opened/';

  /// GET / PATCH `{"notify_friend_activity": bool, "halo_daily_post":
  /// bool}` (both default to true).
  static const String notificationSettings =
      '/api/users/me/notification-settings/';

  // ─────────────────────────────────────────────────────────────────────────
  // Devices (FCM)
  // ─────────────────────────────────────────────────────────────────────────

  /// POST {fid, device_type, device_id?} (older builds send fcm_token)
  static const String fcmRegister = '/api/devices/fcm/register/';

  /// POST {eui, firmwareVersion} once per Halo connection → `{promos: [...]}`
  /// (a week of Plus on the account's first Halo; build in the headers).
  static const String haloConnected = '/api/devices/halo/connected/';

  // ─────────────────────────────────────────────────────────────────────────
  // Social / world
  // ─────────────────────────────────────────────────────────────────────────

  /// Single user by id (friend overlays / relationship refresh).
  static String userDiscover(String userId) =>
      '/api/users/${Uri.encodeComponent(userId)}/';

  /// GET friends; `include=pending_requests,blocked_users` adds those lists.
  static const String friendsList = '/api/friends/';

  static const String friendsRequest = '/api/friends/request/';

  static String friendsRequestRespond(String requestId) =>
      '/api/friends/request/$requestId/respond/';

  static String friendsAction(String userId) => '/api/friends/$userId/action/';

  /// GET combat stats + last challenge for a friend.
  static String friendStats(String friendId) =>
      '/api/friends/${Uri.encodeComponent(friendId)}/stats/';

  // Safety: report / block / support ───────────────────────────────────────

  /// POST {target_type: user|npc|program, target_id, reason, note?, snapshot?}
  /// 201 new, 200 same report again.
  static const String reports = '/api/reports/';

  /// POST blocks, DELETE unblocks (unblock does not restore friendship).
  static String userBlock(String userId) =>
      '/api/users/${Uri.encodeComponent(userId)}/block/';

  /// GET ids of the users the caller has blocked.
  static const String myBlocks = '/api/users/me/blocks/';

  /// GET support contact (no auth).
  static const String safetySupport = '/api/safety/support/';

  // Posts & Chat (noaapi docs/posts-and-chat.md) ────────────────────────────

  /// GET → `{has_halo, terms_accepted, terms_version, can_post, max_chars,
  /// dm_max_chars}`.
  static const String postsMe = '/api/posts/me/';

  /// POST `{version}`: accept the posting rules.
  static const String postsTerms = '/api/posts/terms/';

  /// POST `{text}` → 201 post. GET `?south&west&north&east&cursor` → the
  /// posts inside the bounds, newest first `{posts, next_cursor}`.
  static const String posts = '/api/posts/';

  /// GET `?south&west&north&east&grid` → map bubbles `{grid, cells}`.
  static const String postsGrid = '/api/posts/grid/';

  /// GET `?cursor` → `{post, replies (newest first), next_cursor}`;
  /// DELETE my post.
  static String post(String postId) =>
      '/api/posts/${Uri.encodeComponent(postId)}/';

  /// POST `{text}` → 201 `{post, reply}`.
  static String postReplies(String postId) =>
      '/api/posts/${Uri.encodeComponent(postId)}/replies/';

  /// DELETE my reply.
  static String postReply(String postId, String replyId) =>
      '/api/posts/${Uri.encodeComponent(postId)}/replies/'
      '${Uri.encodeComponent(replyId)}/';

  /// GET `?offset&limit` → `{threads, next_offset}`.
  static const String dms = '/api/dms/';

  /// GET `?cursor` → `{thread_id, messages (newest first), next_cursor,
  /// can_dm}`; POST `{text}` → 201 DM.
  static String dmWith(String userId) =>
      '/api/dms/${Uri.encodeComponent(userId)}/';

  /// POST → `{read: n}`.
  static String dmRead(String userId) =>
      '/api/dms/${Uri.encodeComponent(userId)}/read/';

  /// PUT {latitude, longitude}
  static const String userLocation = '/api/user/location/';

  /// Game user search (`?query=`). WS `users.search` is the fallback.
  static const String gameUsersSearch = '/api/game/users/search/';

  /// Enqueue local/global `update.users.list` when the realtime socket is
  /// not authenticated. Result still arrives over WS.
  static const String gameMapUsers = '/api/game/map/users/';

  /// Everyone in one Global map pile, friends first (build 104+):
  /// `?page=&page_size=` (≤ 50) → `{cellId, count, next, previous, results}`.
  /// Wave 👋 at a player, friend or not → `{waved_at, next_allowed_at}`.
  /// 429 `wave_too_soon`, 403 when either side blocked the other.
  static String gameUserWave(String userId) =>
      '/api/game/users/${Uri.encodeComponent(userId)}/wave/';

  static String gameMapCellUsers(String cellId) =>
      '/api/game/map/cells/${Uri.encodeComponent(cellId)}/users/';

  /// Enqueue local/global `update.user.location` when the realtime socket is
  /// not authenticated. Omit `user_id` / `event` — NoaAPI derives them.
  static const String gameMapLocation = '/api/game/map/location/';

  /// Enqueue `activity.finished` (NPC challenge trigger) when the realtime
  /// socket is not authenticated. Omit `user_id` / `event`.
  static const String gameActivityFinished = '/api/game/activity/finished/';

  // ─────────────────────────────────────────────────────────────────────────
  // Prefs (tune UI)
  // ─────────────────────────────────────────────────────────────────────────

  static const String prefAgents = '/api/pref/agents/';

  // ─────────────────────────────────────────────────────────────────────────
  // API keys
  // ─────────────────────────────────────────────────────────────────────────

  static const String userApiKeys = '/api/user/api-keys/';

  static String userApiKeyDetail(String keyId) => '/api/user/api-keys/$keyId/';

  /// New secret for the same key row; webhooks on it stay linked (noaapi#782).
  static String userApiKeyRotate(String keyId) =>
      '/api/user/api-keys/$keyId/rotate/';

  // ─────────────────────────────────────────────────────────────────────────
  // Game (async enqueue + FCM completion)
  // ─────────────────────────────────────────────────────────────────────────

  /// NPC invite decline only (classic PvC challenge / action / session removed).
  static const String pveResponse = '/api/game/pve/response/';

  static const String nonCombatPveStart = '/api/game/non_combat_pve/start/';

  static const String nonCombatPveAction = '/api/game/non_combat_pve/action/';

  static String nonCombatPveSession(String sessionId) =>
      '/api/game/non_combat_pve/session/$sessionId/';

  static const String pvpChallengeCreate = '/api/game/pvp/challenge/create/';

  /// GET: everything open for the caller, read fresh — live NPC encounter,
  /// open NPC challenges, PvP matches / unseen results, pending friend
  /// requests both ways. The recovery read on login / reconnect / resume.
  static const String gameOpenState = '/api/game/open/';

  static const String pvpChallengeRespond = '/api/game/pvp/challenge/respond/';

  /// POST one quiz answer (sync); 200 returns the updated quiz state.
  static const String pvpChallengeAnswer = '/api/game/pvp/challenge/answer/';

  static String pvpChallenge(String challengeId) =>
      '/api/game/pvp/challenge/$challengeId/';

  /// POST: mark a finished match's result as seen by the caller (clears their
  /// `result_unseen` badge only). Idempotent.
  static String pvpChallengeSeen(String challengeId) =>
      '/api/game/pvp/challenge/$challengeId/seen/';

  /// POST async genesis interact (Kafka); completion via FCM + `GET /users/me/`.
  static const String genesisInteract = '/api/game/genesis/interact/';

  /// GET → the caller's created NPCs, newest first (`npcs[]`).
  static const String playerNpcMine = '/api/game/player-npc/mine/';

  /// DELETE → the owner removes one of their created NPCs (soft delete;
  /// pin leaves the map). 404 `player_npc_not_found` when not the
  /// creator's; a repeat delete is 200.
  static String playerNpcDelete(String npcId) => '/api/game/player-npc/$npcId/';

  /// GET → what shapes the caller's avatar, for Attributes:
  /// `{daily, evolutions, hatch, growth, about}`.
  static const String avatarInfluences = '/api/game/avatar/influences/';

  /// GET → `{shadow: null}` or the waiting shadow (`status` asked /
  /// awaiting_name, with its `picture` once answered).
  static const String shadowCurrent = '/api/game/shadow/current/';

  /// POST {shadow_id, answer, lat, long} → 202; result `shadow_answer_result`.
  static const String shadowAnswer = '/api/game/shadow/answer/';

  /// POST {shadow_id, name} → 202; result `shadow_name_result`.
  static const String shadowName = '/api/game/shadow/name/';

  /// POST {shadow_id} → 202; result `shadow_skip_result` (the shadow is gone).
  static const String shadowSkip = '/api/game/shadow/skip/';

  /// GET one Story connection; opening it marks it read (allows the one
  /// message). Returns the card + my_message / their_message / can_message.
  static String gameConnection(String connectionId) =>
      '/api/game/connections/$connectionId/';

  /// POST {connection_id, text ≤ 500} → 201; the player's one message.
  static const String gameConnectionMessage = '/api/game/connections/message/';

  /// GET → the player's connections from the last 30 days, newest first.
  static const String gameConnections = '/api/game/connections/';

  /// GET → `{pending: null}` or the advice ask waiting for the owner.
  static const String advicePending = '/api/game/advice/pending/';

  /// POST {challenge_id, question?} → the ask goes out (question only when
  /// the owner edited it, 10–300 chars).
  static const String adviceApprove = '/api/game/advice/approve/';

  /// POST {challenge_id} → the ask never goes out.
  static const String adviceDecline = '/api/game/advice/decline/';

  /// GET ?limit= → `{summaries: [...]}`, newest first, each with `read_at`.
  static const String adviceSummaries = '/api/game/advice/summaries/';

  /// POST {challenge_id} when the owner opens a summary → helpers are told.
  static const String adviceSummaryRead = '/api/game/advice/summaries/read/';

  /// POST {challenge_id} → `{success, thanked, already}`: the owner thanks
  /// the helpers (anonymous `advice_thanks` push to each).
  static const String adviceSummaryThanks =
      '/api/game/advice/summaries/thanks/';

  /// GET → `{chapter: …}`: the newest daily world chapter (fresh image link).
  static const String worldChapterLatest = '/api/game/world/chapters/latest/';

  /// GET ?limit=1..50 → `{chapters: […]}`, newest first.
  static const String worldChapters = '/api/game/world/chapters/';

  /// GET → `{recap: null | …}`: the player's newest month recap.
  static const String monthLatest = '/api/game/month/latest/';

  /// GET ?limit=1..12 → `{recaps: […]}`, newest first.
  static const String monthRecaps = '/api/game/month/recaps/';

  /// GET ?mark_seen= → `{circle, invite}`: the player's circle (members
  /// only see members) or open invite. Viewing marks it seen unless false.
  static const String circlesCurrent = '/api/game/circles/current/';

  /// POST {} → join (answer shaped like [circlesCurrent]), decline, leave,
  /// continue (keep going for another round).
  static String circleJoin(String circleId) =>
      '/api/game/circles/$circleId/join/';
  static String circleDecline(String circleId) =>
      '/api/game/circles/$circleId/decline/';
  static String circleLeave(String circleId) =>
      '/api/game/circles/$circleId/leave/';
  static String circleContinue(String circleId) =>
      '/api/game/circles/$circleId/continue/';

  /// POST {question_id, text ≤ 500} → 201: the member's one reply this week.
  static String circleReply(String circleId) =>
      '/api/game/circles/$circleId/reply/';

  /// GET → `{stories: […]}`, newest first.
  static String circleStories(String circleId) =>
      '/api/game/circles/$circleId/stories/';

  /// GET pending evolution questions ({question_id, evolution_level, questions}).
  static const String evolutionQuestion = '/api/game/evolution/question/';

  /// POST {question_id, answers:[...]} → async; result via `evolution_complete`.
  static const String evolutionAnswer = '/api/game/evolution/answer/';

  // ─────────────────────────────────────────────────────────────────────────
  // App version (public — no auth)
  // ─────────────────────────────────────────────────────────────────────────

  /// GET ?platform=ios|android&current_version=X&build=Y → version gate flags.
  static const String appVersionCheck = '/api/v1/app/version-check';

  // ─────────────────────────────────────────────────────────────────────────
  // Billing (App Store subscriptions)
  // ─────────────────────────────────────────────────────────────────────────

  /// GET the account's effective plan and its App Store account token.
  static const String billingEntitlement = '/api/billing/entitlement/';

  /// POST {signed_transaction, reason: purchase|restore|update, product_id?,
  /// transaction_id?} → the entitlement after the server verified it.
  static const String billingAppleTransactions =
      '/api/billing/apple/transactions/';

  // ─────────────────────────────────────────────────────────────────────────
  // TheStage on-device SDK
  // ─────────────────────────────────────────────────────────────────────────

  /// POST {deviceId, keyId, platform} → 200 {confirmed: true}. The server
  /// approves this install's TheStage device key with its own token.
  /// Errors: `{code, detail, errorCode, message}`.
  static const String theStageDeviceKeys = '/api/thestage/device-keys/';
}
