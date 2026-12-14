# Push notifications and realtime

How the app receives server events. There are two transports:

- **Push** through Firebase Cloud Messaging (`firebase_messaging`). Works when the app is in front, in the background, or killed.
- **Realtime** through one authenticated WebSocket. Works only while the app process runs.

Both feed the same parser and router, so a feature handles an event once, whichever transport brought it.

## 1. What it does

- Gets the FCM token and registers it with the backend after sign in. Re-registers when the token rotates.
- Shows pushes: an in-app toast when the app is in front, a system notification otherwise.
- Routes push taps (background, cold start, local notification, toast) to the screen the event names.
- Keeps one WebSocket open while signed in. Sends a heartbeat, reconnects with backoff, and refreshes the access token when the server asks.
- Drops the second copy when the server sends the same event by push and by socket.
- Shows the Halo session status on the iOS lock screen (Live Activity) and in the Android foreground service notification.

## 2. Main files

| Path | Role |
|------|------|
| `lib/features/notifications/services/fcm_service.dart` | `FcmService` (token, listeners, taps), `firebaseMessagingBackgroundHandler`, `attachFcmForegroundMessageListener` |
| `lib/features/notifications/services/push_token_service.dart` | `PushTokenService`, thin adapter to `FcmService` |
| `lib/features/notifications/services/local_notification_service.dart` | `LocalNotificationService` (`flutter_local_notifications`) |
| `lib/features/notifications/services/foreground_user_alert_banner.dart` | `ForegroundUserAlertBanner`: toast vs OS notification, banner dedupe |
| `lib/features/notifications/services/notification_parser.dart` | `isSilentFcmData`, `shouldUpsertInboxFromFcm`, `notificationFromFcmData` |
| `lib/features/notifications/services/notification_handler_registry.dart` | `NotificationHandlerRegistry`: tap handlers per variant |
| `lib/features/notifications/providers/notification_provider.dart` | `NotificationsList` (session-only rows), `NotificationService.markAsRead` |
| `lib/core/constants/fcm_types.dart` | Every push / app-message `type` string, grouped by channel |
| `lib/services/messaging/app_message_parser.dart` | `AppMessageParser`: FCM, WebSocket and tap payloads into one `AppMessage` |
| `lib/services/messaging/app_message_router.dart` | `AppMessageRouter.route`: single dispatch entry |
| `lib/services/messaging/app_message_deduper.dart` | `AppMessageDeduper`: WS and FCM twin dedupe |
| `lib/services/realtime/realtime_connection_service.dart` | `RealtimeConnectionService`: socket, auth, heartbeat, backoff |
| `lib/services/realtime/realtime_ws_url.dart` | `buildRealtimeWebSocketUri`, `realtimeWebSocketHeaders` |
| `lib/services/realtime/map_realtime_transport.dart` | `MapRealtimeTransport`: map frames over WS, HTTP fallback |
| `lib/services/realtime/game_realtime_query_service.dart` | `GameRealtimeQueryService`: request/reply over WS |
| `lib/core/constants/realtime_constants.dart` | `RealtimeConstants`: path, timers, backoff limits |
| `lib/core/constants/realtime_types.dart` | WS `type` strings: control, client, ack, app message |
| `lib/features/messaging/providers/messaging_session_host.dart` | `messagingSessionHost`: connects the socket once per login |
| `lib/services/connectivity_monitoring_service.dart` | `ConnectivityMonitoringService.stateStream` (OS network changes) |
| `lib/services/game_gateway_service.dart` | `GameGatewayService`: `/api/game/*` REST calls whose results come back by WS or push |
| `lib/services/live_activity_service.dart` | `LiveActivityService`: iOS lock-screen card |
| `ios/NoaSessionActivity/` | Widget extension that draws the Live Activity |
| `lib/core/utils/foreground_service.dart` | Android foreground service (`flutter_foreground_task`) |
| `lib/services/background_session_coordinator.dart` | Halo-gated background policy; tells the socket when Halo links or drops |

Not part of the WebSocket: `lib/core/storage/realtime_api_key_store.dart` and `lib/core/utils/realtime_voice_provider_key_format.dart` hold and classify the optional bring-your-own voice model key. `LiveKitController` sends it as `realtimeApiKey` to `ApiEndpoints.livekitTokenGenerate`. It is unrelated to the realtime socket.

## 3. Server contract

### FCM token

| Call | Where | Body |
|------|-------|------|
| `POST ApiEndpoints.fcmRegister` | `DevicesRepository.registerFcmInstallationId` | `fid` (Firebase Installation ID), `device_type` (`ios` / `android`), `app_build`, `app_platform`, `device_id` (when known) |
| `POST ApiEndpoints.authLogout` | `AuthRepository.revokeSession` | `refresh`, `fcmToken`, `deviceId` (optional). The server drops this phone's token from the account. |

The app never calls `FirebaseMessaging.deleteToken`. The token stays on the phone and is registered again for the next account.

### Push payload keys the app reads

- `type`: main switch. Values live in `fcm_types.dart`. camelCase WS types are mapped by `appMessageTypeAliases`.
- `category`: channel, for example `game`, `genesis`, `friend_activity`, `billing`, `posts`, `evolution`.
- `silent`: `true` / `"true"` (and `"1"` in `AppMessageParser._isSilent`) means no banner. A `toast` type with `dismissed: true` is silent too (`isSilentFcmData`).
- `in_app_notification_id`: server inbox row id. Used for mark-read and game POSTs.
- Nested `data`, `payload` and `metadata` maps (or JSON strings) are merged by `flattenNotificationFcmData`.
- `notification.title` / `notification.body`: the visible text.
- Ids used for dedupe: `session_id`, `challenge_id`, `requestId`, `clientRequestId`, `batchIndex`, `id` (friend activity, wave), `eventId` (billing), post / reply / DM ids (`PostsFcmTypes.dedupeId`).
- `persist: false` on a WS frame: never mirrored into `NotificationsList`.
- `halo` / `halo_text` on posts pushes: read by `posts_live_events.dart`.

Other REST calls tied to notifications: `PATCH ApiEndpoints.notificationMarkRead`, `POST ApiEndpoints.friendActivityOpened`, `GET ApiEndpoints.notifications` (only to restore saved game invites, `NotificationsList.restoreGameInvites`), and `GET`/`PATCH ApiEndpoints.notificationSettings`.

### Push types and routing

Defined in `lib/core/constants/fcm_types.dart`. Data messages go to `AppMessageRouter._routeDataMessage`. Taps go to `AppMessageRouter._routeTap`.

| Group | Types | Data path | Tap path |
|-------|-------|-----------|----------|
| `GameFcmTypes` | PvC, non-combat PvE, PvP, `challenge_*`, `encounter_*`, `npc_encounter_closed`, `error` | Game dispatch, inbox mirror, map side effects | `NotificationHandlerRegistry` (encounter, PvP handlers) |
| `GenesisFcmTypes` | `genesis_step_complete`, `genesis_ready_to_hatch`, `genesis_avatar_named`, `genesis_hatch_completed`, `genesis_hatch_failed` | Completes pending genesis waits; hatch staging | `GenesisHatchNotificationHandler` |
| `InboxFcmTypes` | `miniapp_job`, friend request events, relationship row events | Inbox mirror, friend side effects | `FriendNotificationHandler`, `ProgramRunNotificationHandler` |
| `PlayerNpcFcmTypes` | `player_npc_created`, `player_npc_pin_ready`, `player_npc_created_for_you` | Map presence | `player_npc_created_for_you` starts the NPC encounter |
| `ShadowNpcFcmTypes` | `shadow_npc`, `shadow_npc_appeared`, `shadow_picture_ready`, `shadow_*_result` | `shadowNpcProvider`, `GameAsyncCoordinator` | Opens the shadow over the map |
| `StoryConnectionFcmTypes`, `CircleFcmTypes`, `AdviceFcmTypes`, `WorldChapterFcmTypes`, `MonthRecapFcmTypes` | see file | Visible side effects (toast) | Opens the matching overlay on the Home tab |
| `FriendActivityFcmTypes` | `friend_level_up`, `friend_pvp_result` | Toast only, never an inbox row | Reports the open, opens a player card |
| `UserWaveFcmTypes` | `user_wave` | Toast only | Opens the waver's card |
| `BillingFcmTypes` | `billing.plan_changed` (WS), `billing_plan_changed`, `billing_payment_problem`, `billing_plan_ending`, `billing_plan_ended`, `billing_plan_refunded` | Refetches the plan; toast for visible ones | Opens `RouteConstants.plans` |
| `EvolutionFcmTypes` | `evolution_questions_ready`, `evolution_complete`, `evolution_failed` | `EvolutionNotifier.handleEvent` | Starts the evolution conversation |
| `GrowthFcmTypes` | `growth_points`, `growth_points_awarded`, category `growth_points_daily` | `GrowthPointsAwardHandler` plays the "+XP" coin; `growth_points_awarded` is also relayed from the background isolate | `GrowthPointsDailyNotificationHandler` |
| `PostsFcmTypes` | `post_new`, `post_reply`, `post_expired`, `post_daily`, `dm`, `dm_read` | `applyPostsAppMessage` (map, open thread, Halo); toast unless that thread is open | `openPostsFromTap` for `post_reply`, `post_daily`, `dm` |
| `HaloActivityTypes` | `activity_signal`, category `halo` | `HaloActivitySignalHandler`; never a phone banner | none |
| Retired | `story_mode`, `leaderboard_rank_change` | Dropped (`isRetiredAppMessage`) | Dropped |

`shouldSuppressForegroundAlertBanner` lists types that never raise a banner (in-session progress, genesis step completions, Halo activity, retired types).

### Realtime WebSocket

- **URL**: `buildRealtimeWebSocketUri` takes `NoaEnvConstants.apiBaseUrl` and appends `RealtimeConstants.realtimePath` (`/ws/realtime/`). The base URL comes from `API_BASE_URL` in `.env`, else the older `DEV_API_BASE_URL` / `PROD_API_BASE_URL` keys. `https` becomes `wss`; anything else becomes `ws`.
- **Auth**: `realtimeWebSocketHeaders` puts `Authorization: Bearer <access token>` on the upgrade request, plus the `AppBuildInterceptor.headers()` build headers. No credentials in the URL.
- **Ready**: the server sends `connection.ready` with `userId`. Until then the connect counts as pending.

Server to client, control (handled in `RealtimeConnectionService._onSocketData`, never routed):

| Type | Effect |
|------|--------|
| `connection.ready` | Phase `connected`, flush outbound queue, reset auth retry |
| `pong` (JSON) or plain text `pong!` | Records the pong, clears the watchdog |
| `auth.session.replaced` | `AccessTokenRefresher.expireSession`; `suspended` when `errorCode` is `account_suspended` |
| `auth.session.invalid` | `AccessTokenRefresher.rejectCredentials` (sign out) |
| `auth.token.expired` | Refresh the access token, reconnect |
| `connection.error` | Logged; the close that follows reconnects with backoff |
| `quota.updated` | `QuotaNotifier.applyServerQuota` |
| `error`, `unsupported_message_type`, `invalid_json` | Logged. An `error` with `category` `game` or `genesis` is routed as an app message (`isRoutableAsyncJobErrorEnvelope`) |
| `RealtimeAckTypes` (`miniapp.request.*`, `program.node.execution.*`, `game.event.queued`, `game.event.failed`, `user_map.error`) | Logged; `game.event.failed` and `user_map.error` also go to `GameRealtimeQueryService.tryDeliverRaw` |

Server to client, app messages (routed through `AppMessageRouter`): every push type above, plus `global_map_users` (wire `globalMapUsers`), `npc_data_and_nearby_users_data`, `map.users.changed`, `miniapp_job` (wire `miniappJob`), `program_node_execution` (wire `programNodeExecution`), `miniapp.webhook.received`, and query replies (`realtimeGameQueryResultTypes`).

Client to server:

| Type | Sender | Fallback |
|------|--------|----------|
| `ping` | heartbeat timer | none |
| `update.user.location`, `update.users.list`, `activity.finished` | `MapRealtimeTransport` via `sendJsonNow` | HTTP `gameMapLocation`, `gameMapUsers`, `gameActivityFinished` |
| `map.view.keepalive`, `map.view.closed` | `map_view_keepalive.dart` | none (WS only) |
| `users.search`, `user.me.get` | `GameRealtimeQueryService` with a `clientRequestId`, 20 s timeout | caller handles the timeout |

`miniapp.request.create` and `program.node.execute` are declared in `RealtimeClientTypes`, but no code in `lib/` sends them.

## 4. Flows

### Sign in and token registration

1. `main` calls `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)` and `attachFcmForegroundMessageListener` before `runApp`.
2. After the first frame, reading `fcmServiceProvider` runs `FcmService.initialize`: iOS foreground presentation is set to no alert, badge on, no sound. Then it fetches the token, listens to `onTokenRefresh`, attaches tap listeners and handles the cold-start message.
3. `_fetchAndSaveTokenImpl`: on iOS it waits for `getAPNSToken`; if that is null the fetch is skipped for now. Then `getToken`.
4. `_registerTokenWithBackendImpl`: with no session (or a locked Keychain) the token is kept as `_pendingToken`. With a session it calls `registerFcmToken`. A failure keeps it pending.
5. After login (`login_auth_provider.dart`) and session restore (`AppStateManager`), `PushTokenService.syncPendingToken` registers the pending token.
6. The OS permission prompt runs only in `synchronizeOsNotificationAuthAndToken`, and only after the in-app consent sheet is done with notifications opted in. It is called from `navigation_shell_startup.dart` and `tutorial_choice_handlers.dart`.

### Push arrives

| App state | Entry | What happens |
|-----------|-------|--------------|
| Front | `FirebaseMessaging.onMessage` | `handleForegroundMessage`: a visible, non-silent push goes to `ForegroundUserAlertBanner.maybeShowFromFcm` (toast in front, nothing if the event's own overlay is open). Then `AppMessageParser.parseFromRemoteMessage` and `AppMessageRouter.route` with channel `fcmForeground`. |
| Background or killed | `firebaseMessagingBackgroundHandler` (top-level, `vm:entry-point`) | `growth_points_awarded` is sent to the running app through the `IsolateNameServer` port `_mainIsolateRelayPortName`; if no app is running it is dropped. Mini-app job and review pushes are saved to `PendingProgramFcmCache` / `ProgramReviewFcmCache` and replayed on the next `initialize`. Silent and suppressed types stop here. A push with a `notification` block is shown by the OS. A data-only push with a body is shown with `LocalNotificationService.showNotification`. |
| Tap from background | `onMessageOpenedApp` | `_routeNotification` with channel `fcmTap` |
| Tap from killed | `getInitialMessage` | Same, after `_waitForAppReady` (up to 12 s) |
| Tap on local notification or toast | `routeLocalNotificationTap` | `AppMessageParser.parseFromTapPayload`, channel `fcmTap` |

In the router, a non-WS message is ignored when signed out. Taps skip the deduper and wait for a navigator context.

### Avoiding double handling

- `AppMessageDeduper.shouldProcess` builds a key from `type` plus business ids. The FCM `messageId` is used only when the payload has no business id, so a push and its socket twin share one key. It keeps the last `maxKeys` (128) keys.
- Always processed (no stable id): `miniapp.webhook.received`, relationship row events, `map.users.changed`.
- Taps (`fcmTap`) always run; handlers are idempotent.
- Banners: `ForegroundUserAlertBanner.claim` keys on `userAlertBannerDedupeKey`, so a WS alert (`maybeShowFromWebsocket`) and its FCM twin show once. A completed mini-app build skips the FCM banner because the app shows its own toast.
- Inbox rows: `NotificationsList.upsertFromFcm` replaces a row with the same id.
- On logout the deduper is reset (`AppStateManager`, STEP 3).

### Realtime connect and reconnect

1. `messagingSessionHost` runs when signed in: `resetForLogin`, then `ensureConnected`, then a quota refresh.
2. `_connect` gets a fresh token from `AccessTokenRefresher.ensureFreshAccessToken`. No token means phase `disconnected`.
3. If `connection.ready` does not arrive within `connectTimeout` (15 s), the socket is closed and a reconnect is scheduled.
4. Heartbeat: `{"type":"ping"}` every `heartbeatInterval` (10 s) in front, every `backgroundHeartbeatInterval` (35 s) in the background with Halo linked. No pong within `pongTimeout` (10 s) closes and reconnects.
5. Backoff in `_backoffDelay`: `initialReconnectDelay` doubled per attempt, capped at `maxReconnectDelay` (30 s). The attempt counter stops at `maxReconnectAttempts` (12), but retries continue at the cap while the app keeps a socket.
6. Background without Halo: the heartbeat pauses and a dropped socket is not reopened (push covers events). Background with Halo: a drop resets the backoff only if the socket stayed up `backgroundStableSocket` (5 min).
   While backgrounded, `MapPresenceNotifier` (`map_presence_provider.dart`) sends no `update.users.list` and skips marker repaints; server pushes still go to the disk cache. On resume it repaints and asks for one fresh snapshot.
7. Resume: backoff resets. If the last pong is older than `staleConnectionThreshold` (35 s + 10 s), the socket is replaced.
8. Network back (`ConnectivityMonitoringService.stateStream`): reconnect. The offline banner calls `reconnectNow`.
9. A close with code `authCloseCode` (4401) and no auth event first: refresh the token once, then reconnect.
10. Outbound frames sent with `sendJson` while down are queued (`maxOutboundQueueSize`, 50, oldest dropped) and flushed on `connection.ready`. `sendJsonNow` never queues; map callers fall back to HTTP.

### Sign out

1. `AppStateManager.logout` calls `FcmService.releaseTokenForLogout`. It returns the token and clears `_registeredToken`, so the next login registers again even if the server call fails.
2. Cleanup STEP 3: `RealtimeConnectionService.disconnect` (stops reconnects), deduper reset, game and program coordinators cancelled.
3. Cleanup STEP 4: `_revokeServerSession` posts to `authLogout` with the refresh token, `fcmToken` and `deviceId`.

## 5. Platform notes

### iOS

- `ios/Runner/Info.plist` `UIBackgroundModes`: `bluetooth-central`, `audio`, `remote-notification`. `NSSupportsLiveActivities` is true.
- `aps-environment` is `development` in `Runner.entitlements` and `production` in `RunnerRelease.entitlements`.
- `AppDelegate.swift` sets the `UNUserNotificationCenter` delegate and forwards `willPresent` to FlutterFire so Dart `onMessage` fires.
- Live Activity: `LiveActivityService` uses the `live_activities` plugin with the App Group in `_kAppGroupId`. It starts when Halo links (iOS allows a start only in the foreground), takes over a card left by an earlier run, and ends when the user stops Noa, logs out, or the BLE link stays lost for `_kHaloLostGrace` (30 min). Updates are local (`updateActivity`), change-only and at least `_kUpdateThrottle` (1 s) apart, with keys `status`, `deviceName`, `battery`, `startedAt`. It never keeps the app alive.
- The extension in `ios/NoaSessionActivity/` declares `LiveActivitiesAppAttributes` (the plugin's contract) and reads the shared `UserDefaults` suite. The target `NoaSessionActivityExtension` is already in `Runner.xcodeproj`.

### Android

- `AndroidManifest.xml` declares `ForegroundService` from `flutter_foreground_task` with `foregroundServiceType="connectedDevice|microphone|mediaPlayback"`, `exported="false"`, `stopWithTask="false"`. The plugin's `RebootReceiver` is removed.
- Permissions: `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `FOREGROUND_SERVICE_MICROPHONE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`.
- FCM default channel is `noa_notifications` (manifest meta-data), the same channel `LocalNotificationService.showNotification` uses. `friend_activity` is created at init with default importance. Icon: `@drawable/ic_notification`.
- Foreground service (`foreground_service.dart`): channel `noa_foreground_halo_connected`, low importance. Started on Halo connect (`bluetooth_operations_mixin.dart`, `livekit_controller.dart`, `navigation_shell_startup.dart`) only with a device name and `BLUETOOTH_CONNECT` granted. Types: `connectedDevice` always; `microphone` and `mediaPlayback` only with `RECORD_AUDIO`. Options: `allowWakeLock: true`, `autoRunOnBoot: false`, `allowAutoRestart: false`, no repeat event. `updateSessionNotification` mirrors the session status, like the iOS Live Activity.
- `MainActivity.createNotificationChannel` creates `noa_foreground_halo_connected` at start. Its id must match `FlutterForegroundTask.init` in `foreground_service.dart`, or release builds can race channel creation on the first start.
- Types are fixed when the service starts in the foreground, because Android 14+ does not allow starting a `microphone` service from the background. Play Console must declare all three types.
- There is no silent audio track on Android; the foreground service keeps the process alive.
- Optional battery exemption: `SettingsBatteryExemptionTile` (Settings, Halo section, Android only) opens the system `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` dialog. Off by default; the user starts it.
- The foreground service and the background socket heartbeat are both gated on the Halo link. `BackgroundSessionCoordinator._onHaloLinkChanged` calls `RealtimeConnectionService.reevaluateBackgroundPolicy`.

## 6. How to test

Unit tests:

- `test/features/notifications/` (banner, inbox id, inbox upsert, hatch hold, toast person)
- `test/services/messaging/` (parser, deduper, router genesis / evolution / retired, friend activity, wave tap, growth award)
- `test/services/realtime/realtime_ws_url_test.dart`, `test/services/realtime/game_realtime_query_test.dart`
- `test/services/auth/access_token_refresher_test.dart`
- `test/features/world/map_view_keepalive_test.dart`, `test/features/world/map_ws_presence_test.dart`
- `test/services/game/miniapp_job_fcm_test.dart`, `test/features/programs/pending_program_fcm_cache_test.dart`, `test/features/programs/miniapp_review_fcm_test.dart`
- `test/features/evolution/evolution_fcm_types_test.dart`
- `test/core/utils/realtime_voice_provider_key_format_test.dart`, `test/core/utils/app_lifecycle_foreground_gate_test.dart`

Run with `flutter test`.

Manual checklist:

- Fresh install, sign in, finish the consent sheet: log shows `FCM token registered with backend`.
- App in front: a visible push shows a toast, not a system banner. Tapping it opens the event.
- App in background: the push shows in the tray. Tap opens the event.
- App killed: tap opens the event after the splash.
- Send the same event by push and socket: one toast, one handler run.
- Turn off the network, then on: the socket reconnects (`WS ← connection.ready`).
- Lock the phone without Halo: heartbeat pauses; unlock reconnects. With Halo linked: heartbeat continues.
- Sign out, then sign in as another user: the token is registered again for the new account.
- iOS with Halo linked: the Live Activity shows and updates. Android: the foreground notification shows the status.

## 7. Related docs

- `docs/VOICE_MODES.md`: voice session, iOS background keep-alive
- `docs/Auth.md`: login, JWT refresh, logout
- `docs/MAP_SYSTEM.md`: map presence over WS
- `docs/CODEBASE_STRUCTURE.md`
