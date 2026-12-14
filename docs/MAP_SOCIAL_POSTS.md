# World map, friends, posts and chat

How the social side of Noa works in the app: the World map, friends,
circles and connections, posts, direct messages, safety and profiles. For how
pins are laid out and drawn see `MAP_SYSTEM.md`. For MapLibre setup see
`MapLibre.md`.

## 1. What it does

- **World map.** One MapLibre map on the Home tab
  (`lib/features/world/ui/pages/world_page.dart`) with two rungs
  (`MapZoomLevel`):
  - **Local**: you in the middle, nearby players and NPCs, pitched and turned
    by the phone compass.
  - **Global**: players around the world as a crowd of faces.
  - A group with more people than it draws gets a small "show more" marker
    (`MapMoreBadge`, label `MapMoreBadge.moreLabel`, no count). On Global a
    crowd block's marker flies the camera to that city
    (`MapCrowdPlacement.cityView`); another pile's marker opens its people
    list. On Local it lists everyone round you, NPCs included
    (`world_page_taps_mixin.dart`).
- **Compass.** On Local the camera turns with the phone heading.
  `DeviceHeadingChannel` reads the native `HeadingMonitor`,
  `MapCompassStabilizer` smooths it, and `MapBearingFollower` eases the
  camera toward it each frame. The stream runs only in the foreground, with
  the Home map on screen, at Local zoom, after onboarding
  (`map_local_compass_provider.dart`).
- **Profile card.** Tapping a face opens `FriendProfileOverlay`. Its avatar
  flies from the map face into the card (`ProfileAvatarFlight`).
- **Friends.** Search players, send, accept, reject or cancel friend
  requests, remove a friend, wave at anyone.
- **Circles and connections.** Small groups and one-to-one "connections"
  brought by freed NPCs (`lib/features/circles/`,
  `lib/features/connections/`).
- **Posts.** Short public posts shown as speech bubbles on the map, with
  reply threads. A post ends 24 h after its last reply
  (`PostsConstants.postTtl`; the server sends `expires_at`).
- **Chat.** Direct messages between friends.
- **Safety.** Report and block from the profile card, posts, replies and
  DMs.

## 2. Main files

| Area | File |
|---|---|
| Map page, camera, taps, search | `lib/features/world/ui/pages/world_page.dart` and `world_page/*_mixin.dart` |
| Who is on the map | `lib/features/world/providers/map_presence_provider.dart`, `services/map_presence_store.dart` |
| Map socket payloads | `lib/features/world/services/map_ws_requests.dart` |
| Socket or HTTP send | `lib/services/realtime/map_realtime_transport.dart` |
| Open-map keepalive | `lib/features/world/services/map_view_keepalive.dart` |
| Pins | `lib/features/world/services/world_native_marker_controller.dart` |
| Map GPS | `lib/features/world/providers/map_user_location_provider.dart` |
| Compass | `lib/features/world/services/device_heading_channel.dart`, `providers/map_local_compass_provider.dart`, `services/map_bearing_follower.dart` |
| Pile list | `lib/features/world/providers/map_pile_members_provider.dart`, `services/map_cell_users_repository.dart` |
| Friend search | `lib/features/world/providers/map_search_provider.dart`, `widgets/map_friend_typeahead.dart` |
| Friends | `lib/features/world/services/friend_service.dart`, `lib/core/api/repositories/friends_repository.dart` |
| Friend events | `lib/features/world/notifications/friend_notification_handler.dart`, `services/friend_relationship_applier.dart` |
| Profile card, wave | `lib/features/world/widgets/friend_profile_overlay.dart`, `profile_wave_button.dart`, `services/user_wave_repository.dart` |
| Location loop | `lib/services/location_update_coordinator.dart` |
| Location consent | `lib/core/utils/location_consent.dart`, `lib/core/utils/location.dart` |
| Location numbers | `lib/core/constants/location_constants.dart`, `map_viewport_constants.dart` |
| Motion (ride/drive) | `lib/services/motion/` |
| Posts and DMs API | `lib/features/posts/services/posts_repository.dart` |
| Map bubbles | `lib/features/posts/providers/posts_grid_provider.dart`, `post_map_bubbles_provider.dart`, `lib/features/world/services/world_post_bubble_layer.dart` |
| Write a post | `lib/features/posts/providers/posts_compose_controller.dart` |
| Threads, chats | `lib/features/posts/providers/post_thread_provider.dart`, `dm_providers.dart`, `dm_threads_provider.dart`, `posts_talk_controller.dart` |
| Live posts and DMs | `lib/features/posts/providers/posts_live_events.dart` |
| Post menus | `lib/features/posts/ui/widgets/posts_menus.dart` |
| Circles | `lib/features/circles/services/circles_repository.dart`, `providers/circle_provider.dart` |
| Connections | `lib/features/connections/services/connections_repository.dart`, `providers/story_connection_provider.dart` |
| Report, block | `lib/core/api/repositories/safety_repository.dart`, `lib/services/safety_service.dart`, `lib/features/safety/providers/safety_provider.dart` |
| Settings | `lib/features/profile/ui/pages/settings_page.dart`, `widgets/settings_live_location_tile.dart` |
| Message routing | `lib/services/messaging/app_message_router.dart` |

## 3. Server contract

Paths are the constants in `lib/core/api/endpoints.dart` (`ApiEndpoints`).

### Map and location

| Constant | Method | App sends | App reads |
|---|---|---|---|
| `userLocation` | PUT | `latitude`, `longitude` | status only |
| `gameMapUsers` | POST | `update.users.list` body without `type`, `event`, user id | `type` of the ack; results come over the socket |
| `gameMapLocation` | POST | `update.user.location` body, same rule | same |
| `gameMapCellUsers(cellId)` | GET | `page`, `page_size` | one page of the pile's people and the total |
| `gameUsersSearch` | GET | `query` | matching users |

`GameMapRepository` uses the two POST routes only when the socket can not
take the message now (`MapRealtimeTransport`). `httpEnqueueBody` strips
`type`, `event`, `user_id` and `userId`.

### Friends and profiles

| Constant | Method | App sends | App reads |
|---|---|---|---|
| `friendsList` | GET | optional `include=pending_requests,blocked_users` | friends; requests and blocks with `include` |
| `friendsRequest` | POST | `receiverId` and `receiver_id` | the request id |
| `friendsRequestRespond(id)` | POST | `action`: `accept`, `reject` or `cancel` | status |
| `friendsAction(userId)` | POST | `action` (the card sends `remove`), optional `reason` | status |
| `friendStats(id)` | GET | | the friend's stats for the card |
| `userDiscover(userId)` | GET | | one user for the card |
| `gameUserWave(userId)` | POST | empty body | wave state |
| `userProfile` | GET, PATCH | PATCH: changed fields, e.g. `locationEnabled` | own profile |
| `userAccountDelete` | DELETE | | status |

### Posts and DMs

| Constant | Method | App sends | App reads |
|---|---|---|---|
| `postsMe` | GET | | `has_halo`, `terms_accepted`, `terms_version`, `can_post`, `max_chars`, `dm_max_chars` |
| `postsTerms` | POST | `version` | same as `postsMe` |
| `posts` | POST | `text` only | the new post |
| `posts` | GET | `south`, `west`, `north`, `east` (optional), `cursor` | `posts`, `next_cursor` |
| `postsGrid` | GET | bounds and `grid` (degrees) | `cells` (`cell_id`, `lat`, `long`, `count`, newest `posts`) |
| `post(id)` | GET, DELETE | GET: `cursor` | `post`, `replies`, `next_cursor` |
| `postReplies(id)` | POST | `text` | the reply (and the updated post) |
| `postReply(id, replyId)` | DELETE | | status |
| `dms` | GET | `offset` | chat threads |
| `dmWith(userId)` | GET, POST | GET: `cursor`; POST: `text` | `messages`, `next_cursor`, `can_dm`; POST: the message |
| `dmRead(userId)` | POST | empty body | status |

A refusal comes back as `ApiException` with an `errorCode` such as
`halo_required`, `terms_required`, `content_refused`, `rate_limited` or
`not_found` (`PostsRepository`).

### Circles and connections

| Constant | Method | App sends |
|---|---|---|
| `circlesCurrent` | GET | `mark_seen` |
| `circleJoin`, `circleDecline`, `circleLeave`, `circleContinue` | POST | empty body |
| `circleReply(id)` | POST | `question_id`, `text` |
| `circleStories(id)` | GET | |
| `gameConnections` | GET | |
| `gameConnection(id)` | GET | |
| `gameConnectionMessage` | POST | `connection_id`, `text` |

### Safety

| Constant | Method | App sends |
|---|---|---|
| `reports` | POST | `target_type`, `target_id`, `reason`, optional `note`, optional `snapshot` (`name`, `text`, `image_url`) |
| `userBlock(userId)` | POST, DELETE | block, unblock |
| `myBlocks` | GET | (reads blocked ids) |
| `safetySupport` | GET | (reads the support email) |

`target_type` is one of `ReportTargetType`: `user`, `npc`, `program`, `post`,
`post_reply`, `dm`. `reason` is one of `ReportReason`.

### Realtime events

Client to server (`RealtimeClientTypes`):

- `update.users.list`: `map` (`local` or `global`), `viewport`, `location`,
  `clientRequestId`.
- `update.user.location`: `map`, `location`. No `clientRequestId` on purpose
  (see `MapWsRequests.updateUserLocation`).
- `map.view.keepalive`, `map.view.closed`: socket only.
- `users.search`: fallback when HTTP search fails.

Server to client, handled for these features:

- Map: `global_map_users` (`users`, `clusters`), `npc_data_and_nearby_users_data`
  (`placements`, `users`), `map.users.changed` (`map`, optional `users`,
  `removed_ids`). Acks `game.event.queued`, `game.event.failed` and
  `user_map.error` are logged, not routed (`RealtimeAckTypes`).
- Friends (`InboxFcmTypes`): `friend_request`, `friend_request_accepted`,
  `friend_request_rejected`, `friend_request_sent`,
  `friend_request_cancelled`, `friend_removed`, `user_blocked`,
  `user_unblocked`. Also `user_wave` and `friend_activity`
  (`friend_level_up`, `friend_pvp_result`).
- Posts and chat (`PostsFcmTypes`, category `posts`): `post_new`,
  `post_reply`, `post_expired`, `post_daily`, `dm`, `dm_read`.
- Circles (`CircleFcmTypes`): `circle_invite`, `circle_started`,
  `circle_question`, `circle_story`, `circle_ending`.
- Connections (`StoryConnectionFcmTypes`): `story_connection`,
  `story_connection_message`, `player_nearby`, `same_place`.

The same types can arrive as push notifications. `AppMessageDeduper` drops
the second copy.

## 4. Flows

### Open the map

1. `WorldPage` loads the bundled style and the map surface.
2. `MapPresenceNotifier` sends `update.users.list` for the rung on screen,
   debounced by `MapViewportConstants.viewportUsersDebounce`. Global asks a
   box of `worldPresenceHalfSpanMeters` round the place being explored
   (`mapExplorationCenterProvider`), else round you; Local asks
   `localNpcPresenceHalfSpanMeters` round you.
3. A repeat Global ask within `globalPresenceRefreshMinInterval` and
   `globalPresenceRefreshMinMoveMeters` is skipped.
4. The answer (`global_map_users` or `npc_data_and_nearby_users_data`) is
   stored per rung in `MapPresenceStore`. Switching rungs swaps the bucket.
5. While the map is open, `MapViewKeepalive` sends `map.view.keepalive` every
   `mapViewKeepaliveInterval`. Leaving the map, switching rungs or going to
   the background sends `map.view.closed`. While a view is open the server
   sends `map.users.changed`, `post_new` and `post_expired` for it.
6. If location is off, the map stays a plain surface. A tap on it shows
   `MapLocationOffPrompt`, which asks the OS again or opens Settings.

### Location update

1. `LocationUpdateCoordinator` ticks every `LocationConstants.updateInterval`
   while logged in, and at once on resume.
2. Each tick reads `LocationConsent.current()`. Not granted: nothing is sent.
3. It reads a fix (cached when fresh enough, `lastKnownMaxAge`).
4. REST `PUT userLocation` at most every `restUpdateInterval`, and only after
   a move of `stationaryThresholdMeters`.
5. Map `update.user.location` after a move of `mapWsThresholdMeters`
   (`mapWsWalkingThresholdMeters` while walking or running), over the socket
   or `gameMapLocation`.
6. While riding or driving (`MotionMode.freezesMap`) REST and map pushes
   stop. When the ride ends, one forced tick runs.

### See a friend

1. The search box (`MapFriendTypeahead`) filters friends locally, then adds
   server results from `gameUsersSearch`.
2. Tapping a result moves the camera to that user and opens the card.
3. The card reads `userDiscover` (cached by `ProfileDetailCache`) and, for a
   friend, `friendStats`.
4. From the card: add friend, accept, remove, wave, message, report, block.
5. Friend events update the map and lists locally
   (`FriendRelationshipApplier`) without a network read.

### Create a post

1. `PostsComposeController.openCompose` reads `postsMe`.
2. No Halo (`has_halo` false): a card explains posting is for Halo owners.
3. Rules not accepted: the rules card, then `POST postsTerms`.
4. The text is checked against `max_chars` (fallback
   `PostsConstants.postMaxChars`) and sent with `POST posts`. The app sends
   no location: the server places the post (`PostLocation`, `exact` or
   `city`).
5. The post is added to the map at once (`PostsGridNotifier.addPost`) and its
   thread opens.
6. The map asks for bubbles once the camera rests
   (`MapPostBubbleConstants.areaDebounce`). Small areas
   (`listModeMaxSpan`) use the list, so each post gets its own bubble; larger
   ones use `postsGrid`. The same area is not asked again within
   `sameAreaFresh`.

### Send a message

1. "Message" on a friend's card or a row in Chats calls
   `PostsTalkController.openDm`.
2. `DmChatNotifier.open` reads `dmWith(userId)` and marks the chat read.
   `can_dm` from the server decides if the input shows.
3. First message ever: the posting rules come first.
4. `send` checks `dm_max_chars` and posts to `dmWith(userId)`.
5. Incoming `dm` adds the message to the open chat and the chat list.
   `dm_read` marks my messages read. `post_reply`, `post_daily` and `dm` can
   also show on Halo when the event carries `halo: true`.

### Report or block

1. Profile card: Report or Block (`friend_profile_overlay.dart`).
2. Post, reply or DM: long-press menu (`posts_menus.dart`). Own posts and
   replies get Delete instead of Report.
3. Report opens `ReportDialog`, then `POST reports` with a snapshot of what
   the reporter saw. The reported item is hidden for the reporter.
4. Block posts to `userBlock`. Their posts are reloaded off the map and the
   chat list is refreshed. `user_blocked` and `user_unblocked` events hide or
   show that user on every device of the account.
5. `SafetyNotifier.refreshBlocked` reads `myBlocks` on login, resume and
   reconnect.

## 5. Privacy

- Nothing about location is sent unless `LocationConsent.granted` (permission
  given and location services on).
- What is sent, when granted:
  - `PUT userLocation`: latitude and longitude.
  - `update.user.location` and `update.users.list`: latitude, longitude, map
    mode and, for the list, the viewport.
  - The voice agent gets the fix over LiveKit while Noa is connected
    (`publishUserLocationFix`), and the `location_consent` participant
    attribute in every state.
- iOS asks for When-In-Use only and never requests background updates
  (`LocationConstants._settings`). In the background the loop uses the cached
  fix.
- The map's own GPS stream runs only in the foreground with the Home map on
  screen (`mapLocationStreamAllowed`).
- **Friend visibility** is a separate profile switch, `locationEnabled`
  (`SettingsLiveLocationTile`). It is on by default. When off, the app still
  sends location, and the server hides it from friends.
- Posts carry the location the server gives them. The app sends only text.
- Blocked users are hidden on the map, in search and in posts and chats.

## 6. How to test

Unit tests:

- Map: `test/features/world/` (for example `map_ws_presence_test.dart`,
  `map_view_keepalive_test.dart`, `map_pile_members_test.dart`,
  `map_more_badge_test.dart`, `map_location_off_prompt_test.dart`,
  `map_location_stream_gate_test.dart`, `device_heading_channel_test.dart`,
  `map_compass_stabilizer_test.dart`, `map_bearing_follower_test.dart`,
  `profile_avatar_flight_test.dart`, `user_wave_test.dart`,
  `friend_request_failure_message_test.dart`).
- Location: `test/core/utils/location_consent_test.dart`,
  `test/features/onboarding/location_gate_state_test.dart`,
  `location_gate_os_prompt_test.dart`,
  `test/core/constants/map_viewport_bbox_test.dart`,
  `test/services/motion/`.
- Friends: `test/core/api/friend_extras_parse_test.dart`,
  `friend_stats_mapper_test.dart`, `friend_api_mapper_discover_user_test.dart`,
  `test/services/messaging/app_message_deduper_relationship_test.dart`,
  `friend_activity_alert_test.dart`.
- Posts and DMs: `test/features/posts/`.
- Circles and connections: `test/features/circles/circle_test.dart`,
  `test/features/connections/story_connection_test.dart`.
- Safety: `test/features/safety/safety_repository_parse_test.dart`,
  `test/services/report_failure_message_test.dart`.
- Endpoints: `test/core/api/endpoints_critical_paths_test.dart`.

Run: `flutter test test/features/world test/features/posts`.

Manual checklist (two test accounts on two phones):

- [ ] Location on: Local shows you; pinch out to Global and back.
- [ ] Location off: plain map; a tap shows the prompt.
- [ ] Turn the phone on Local: the map turns with it.
- [ ] Tap a "show more" marker on Global: the camera flies to that city.
- [ ] Search the other account, send a request, accept it on phone two.
- [ ] Turn off live location on phone two: phone one no longer sees it.
- [ ] Write a post (Halo paired): rules first time, bubble on both maps.
- [ ] Reply from phone two: the thread updates on phone one.
- [ ] DM both ways: read marks and the chat list update.
- [ ] Report a post and a DM: each hides for the reporter.
- [ ] Block: the user leaves the map, posts and Chats on both devices of
      the account; unblock brings them back.

## 7. Related docs

- `MAP_SYSTEM.md`: Local and Global layout, the crowd, pins and caches.
- `MapLibre.md`: the map package, style, tiles and cache.
- `PUSH_REALTIME.md`: socket and push delivery.
- `CODEBASE_STRUCTURE.md`: where features live.
