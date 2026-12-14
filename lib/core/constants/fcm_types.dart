import 'dart:convert';

// All backend FCM / inbox payload `type` strings (game, genesis, inbox).

/// Game channel (`category: game`).
abstract final class GameFcmTypes {
  static const pvcChallengeReceived = 'pvc_challenge_received';
  static const pvcChallengeDeclined = 'pvc_challenge_declined';
  static const pvcEncounterStarted = 'pvc_encounter_started';
  static const pvcRoundResult = 'pvc_round_result';
  static const pvcBattleOver = 'pvc_battle_over';

  static const nonCombatPveEncounterStarted =
      'non_combat_pve_encounter_started';
  static const nonCombatPveRoundResult = 'non_combat_pve_round_result';

  /// User-facing inbox / push invite before async non-combat session start.
  static const nonCombatInvite = 'non_combat';

  /// User-facing inbox / push invite before classic PvC challenge Y/N.
  static const pveStart = 'pve_start';

  static const pvpGenerationComplete = 'pvp_generation_complete';

  /// Inbox / REST alias for [pvpChallengeAccepted].
  static const challengeAccepted = 'challenge_accepted';
  static const pvpChallengeAccepted = 'pvp_challenge_accepted';
  static const pvpChallengeDecline = 'pvp_challenge_decline';
  static const pvpActionComplete = 'pvp_action_complete';
  static const pvpBattleOver = 'pvp_battle_over';

  /// Round resolved by the opponent's move — sent to the player who did not
  /// submit (`your_turn`, `awaiting_name`, `narrative`, `carryover_text`).
  static const challengeRoundResolved = 'challenge_round_resolved';

  /// Move rejected as out of turn (`code: not_your_turn`) — silent, sent to
  /// the submitter only. The action POST is async (202), so this is the only
  /// signal.
  static const challengeTurnConflict = 'challenge_turn_conflict';

  /// The other participant cancelled a pending or live challenge.
  static const challengeCancelled = 'challenge_cancelled';

  /// Nobody accepted the challenge before its deadline (sent to both).
  static const challengeExpired = 'challenge_expired';

  /// Socket-only, to the viewer's other devices: they opened the result.
  static const challengeResultSeen = 'challenge_result_seen';

  static const error = 'error';

  /// Player left NPC proximity mid-encounter (WS / FCM).
  static const encounterOutOfRange = 'encounter_out_of_range';

  /// Move/answer sent to an encounter the server already finished (won, lost
  /// or completed). Handled like [encounterOutOfRange]: dismiss with the body.
  static const encounterAlreadyEnded = 'encounter_already_ended';

  /// An admin hid or deleted the NPC: every live encounter with it is over
  /// (`session_id`, `profile_slug`, `reason: npc_unavailable`). Silent; a
  /// fresh pin snapshot follows and removes its pin.
  static const npcEncounterClosed = 'npc_encounter_closed';

  /// Non-combat start refused as state, not an error (`code: too_far`,
  /// `retryable: false`). The server's copy is in the body.
  static const encounterConflict = 'encounter_conflict';

  static const Set<String> clientHandled = {
    ShadowNpcFcmTypes.answerResult,
    ShadowNpcFcmTypes.nameResult,
    ShadowNpcFcmTypes.skipResult,
    pvcChallengeReceived,
    pvcChallengeDeclined,
    pvcEncounterStarted,
    pvcRoundResult,
    pvcBattleOver,
    nonCombatPveEncounterStarted,
    nonCombatPveRoundResult,
    pvpGenerationComplete,
    pvpChallengeAccepted,
    pvpChallengeDecline,
    pvpActionComplete,
    pvpBattleOver,
    challengeRoundResolved,
    challengeTurnConflict,
    challengeCancelled,
    challengeExpired,
    error,
    encounterOutOfRange,
    encounterAlreadyEnded,
    npcEncounterClosed,
    encounterConflict,
  };
}

/// Genesis channel (`category: genesis`).
abstract final class GenesisFcmTypes {
  static const stepComplete = 'genesis_step_complete';
  static const readyToHatch = 'genesis_ready_to_hatch';
  static const avatarNamed = 'genesis_avatar_named';

  /// Persisted banner after async avatar generation (step 5 naming).
  static const hatchCompleted = 'genesis_hatch_completed';

  /// The hatch did not complete; the server is back on `ready_to_hatch`.
  /// Re-sending [hatchStep] (no answer needed) starts it again.
  static const hatchFailed = 'genesis_hatch_failed';

  /// Genesis step whose answer starts the hatch (`retry_onboarding_step`).
  static const int hatchStep = 4;

  /// Completes a pending [GenesisService.interact] [waitFor].
  static const Set<String> interactCompletionTypes = {
    stepComplete,
    readyToHatch,
    avatarNamed,
  };

  static const Set<String> clientHandled = {
    ...interactCompletionTypes,
    hatchCompleted,
    hatchFailed,
  };
}

/// Inbox / social / miniapp payload types (REST + FCM).
abstract final class InboxFcmTypes {
  static const miniappJob = 'miniapp_job';
  static const friendRequest = 'friend_request';
  static const friendRequestAccepted = 'friend_request_accepted';
  static const friendRequestRejected = 'friend_request_rejected';

  /// Silent socket-only relationship events (noaapi, 2026-10-07): each
  /// carries the other user's row in `user` with the committed
  /// `requestStatus`, sent to every device of both users.
  static const friendRequestSent = 'friend_request_sent';
  static const friendRequestCancelled = 'friend_request_cancelled';
  static const friendRemoved = 'friend_removed';
  static const userBlocked = 'user_blocked';

  /// Socket-only, to the caller's devices. `user.requestStatus` stays
  /// `blocked` when the other user still blocks the caller.
  static const userUnblocked = 'user_unblocked';

  static const Set<String> relationshipRowEvents = {
    friendRequestSent,
    friendRequestCancelled,
    friendRemoved,
    userBlocked,
    userUnblocked,
  };
}

/// Player-created NPC async results (WS / app-message).
abstract final class PlayerNpcFcmTypes {
  static const playerNpcCreated = 'player_npc_created';
  static const playerNpcPinReady = 'player_npc_pin_ready';

  /// To the friend a creator placed an NPC for (`npc_id`, `npc_name`,
  /// `slug`, `creator_display_name`). Only its tap is handled: it starts
  /// the NPC's message straight away. Not part of [matches].
  static const playerNpcCreatedForYou = 'player_npc_created_for_you';

  static bool matches(String? type) {
    final t = type?.trim() ?? '';
    return t == playerNpcCreated || t == playerNpcPinReady;
  }
}

/// Shadow NPC (`category: game`). A shadow asks one open question about the
/// player's life; a real answer frees it, its picture is drawn from the
/// question, and the player names it as their NPC on the map.
abstract final class ShadowNpcFcmTypes {
  /// Visible: a shadow is waiting (`shadow_id`, `encounter_name`,
  /// `question`). Never expires. Tap opens it in the NPC talk overlay.
  static const shadowNpc = 'shadow_npc';

  /// Visible, once per freed NPC after its silent `player_npc_pin_ready`
  /// (`npc_id`, `slug`, `name`, `image_url`, `lat`, `long`, `thank_you`).
  /// Tap opens the map at the NPC.
  static const appeared = 'shadow_npc_appeared';

  /// Silent: the answered shadow's picture is drawn (`shadow_id`, `npc_id`,
  /// `image_url`), so the reveal can show it.
  static const pictureReady = 'shadow_picture_ready';

  /// Silent job results of `shadow/answer/`, `shadow/name/`, `shadow/skip/`.
  static const answerResult = 'shadow_answer_result';
  static const nameResult = 'shadow_name_result';
  static const skipResult = 'shadow_skip_result';

  static const Set<String> visible = {shadowNpc, appeared};
  static const Set<String> results = {answerResult, nameResult, skipResult};

  static bool matches(String? type) {
    final t = type?.trim() ?? '';
    return visible.contains(t) || results.contains(t) || t == pictureReady;
  }
}

/// Story connections (`category: connection`): a freed NPC tells two players
/// what they share; each can send the other one message.
abstract final class StoryConnectionFcmTypes {
  /// The connection card (`connection_id`, `title`, `connection`, `message`,
  /// `other_user_id`, `other_avatar_name`, …). Tap opens it in the NPC talk
  /// overlay, told by the freed NPC (never a Noa session).
  static const connection = 'story_connection';

  /// The other player's one message (`connection_id`, `message_id`, `text`,
  /// `from_avatar_name`, `can_reply`). Tap opens that connection.
  static const message = 'story_connection_message';

  /// Meet in person / Same place, same time: a connection like
  /// [connection] (same payload, plus `kind`, `thing`, `hello`; same place
  /// adds `place_name` and `text`). Tap opens it the same way.
  static const nearby = 'player_nearby';
  static const samePlace = 'same_place';

  /// The ones that bring a connection card (everything but [message]).
  static const Set<String> cards = {connection, nearby, samePlace};

  static const Set<String> all = {...cards, message};

  static bool matches(String? type) => all.contains(type?.trim() ?? '');
}

/// "Your month in Noa" (`category: game`): on the 1st, a recap of the
/// month before (`recap_id`, `month`). Tap reads `month/latest/`.
abstract final class MonthRecapFcmTypes {
  static const recap = 'month_recap';
}

/// Circles (`category: circle`): a few players who share one thing, a
/// question a week and a Sunday story. Every tap reads
/// `GET circles/current/` and opens what the push is about.
abstract final class CircleFcmTypes {
  /// A freed NPC invites the player (`circle_id`, `thing`, `npc`,
  /// `npc_line`). Names nobody.
  static const invite = 'circle_invite';

  /// The circle started (or a new round did): `members_count`, `round`.
  static const started = 'circle_started';

  /// This week's question (`question_id`, `question`).
  static const question = 'circle_question';

  /// The Sunday story (`story_id`, `week`).
  static const story = 'circle_story';

  /// It ends in a couple of days: keep going? (`ends_at`).
  static const ending = 'circle_ending';

  static const Set<String> all = {invite, started, question, story, ending};

  static bool matches(String? type) => all.contains(type?.trim() ?? '');
}

/// Advice NPC, the owner's side (`category: game`): Noa brings back what
/// other players advised (`challenge_id`, `message`, `tips[]`, `count`).
/// Visible, stored in the inbox; the advisor's ask is a normal
/// `non_combat` challenge with `kind: advice`.
abstract final class AdviceFcmTypes {
  static const summary = 'advice_summary';

  /// Visible to the owner: their freed shadow wants to ask other players
  /// this (`challenge_id`, `question`, `shadow`, `expires_at`; 48 h).
  static const approval = 'advice_approval';

  /// Visible to a helper: the owner read the summary their advice was in
  /// (`message`, `npc`).
  static const read = 'advice_read';

  /// Visible to a helper: the owner said thanks (`message`, `npc` with
  /// `helped_count`). Anonymous, like [read].
  static const thanks = 'advice_thanks';

  static const Set<String> all = {summary, approval, read, thanks};
}

/// The daily world chapter (13:00 UTC, days with player events only): the
/// same for every player on the new app (`chapter_id`, `number`, `date`,
/// `title`, `text`, `image_url`). Tap opens it, read aloud.
abstract final class WorldChapterFcmTypes {
  static const chapter = 'world_chapter';
}

/// Friend activity channel (`category: friend_activity`): a friend levelled
/// up or a PvP match between friends ended.
///
/// Each alert arrives as a visible push and as a socket message with the same
/// data; `data.id` is unique per recipient and dedupes the two. Never an
/// inbox row. A tap opens a player card and reports the open
/// (`POST /api/notifications/friend-activity/{id}/opened/`).
abstract final class FriendActivityFcmTypes {
  static const category = 'friend_activity';
  static const levelUp = 'friend_level_up';

  /// Retired: older builds still get it; this app drops it unhandled.
  static const leaderboardRankChange = 'leaderboard_rank_change';
  static const pvpResult = 'friend_pvp_result';

  static const Set<String> all = {levelUp, leaderboardRankChange, pvpResult};

  static bool matches({String? type, String? category}) {
    return all.contains(type?.trim() ?? '') ||
        (category?.trim() ?? '') == FriendActivityFcmTypes.category;
  }
}

/// "`name` says 👋": a player waved at this one (friend or not). Push and
/// socket twin with the sender as `user` (`userId`, `name`, `avatar`,
/// `avatarId`, `avatarVersion`, `requestStatus`), like the friend events,
/// plus `id` / `waved_at`. A toast only, never an inbox row; a tap opens
/// the sender's card, where the same 👋 waves back.
abstract final class UserWaveFcmTypes {
  static const wave = 'user_wave';

  /// What tells one wave from another: its `id`, else who waved and when.
  /// Empty when [flat] is not a wave.
  static String dedupeId(Map<String, dynamic> flat) {
    if (flat['type']?.toString().trim() != wave) {
      return '';
    }
    final id = flat['id']?.toString().trim() ?? '';
    if (id.isNotEmpty) {
      return id;
    }
    final user = flat['user'];
    final sender = user is Map
        ? user['userId']?.toString().trim() ?? ''
        : RegExp(r'"userId"\s*:\s*"([^"]+)"')
                  .firstMatch(user?.toString() ?? '')
                  ?.group(1) ??
              '';
    final at = flat['waved_at']?.toString().trim() ?? '';
    return '$sender@$at';
  }
}

/// Plan changes (`category: billing`). Each carries the account's new
/// entitlement; the app refetches it rather than trusting the push copy
/// (FCM data values are strings). `billing.plan_changed` is the WebSocket
/// twin of the silent `billing_plan_changed`; the other types are visible
/// alerts. Never inbox rows.
abstract final class BillingFcmTypes {
  static const category = 'billing';
  static const planChangedRealtime = 'billing.plan_changed';
  static const planChanged = 'billing_plan_changed';
  static const paymentProblem = 'billing_payment_problem';
  static const planEnding = 'billing_plan_ending';
  static const planEnded = 'billing_plan_ended';
  static const planRefunded = 'billing_plan_refunded';

  static const Set<String> all = {
    planChangedRealtime,
    planChanged,
    paymentProblem,
    planEnding,
    planEnded,
    planRefunded,
  };

  static bool matches({String? type, String? category}) {
    return all.contains(type?.trim() ?? '') ||
        (category?.trim() ?? '') == BillingFcmTypes.category;
  }
}

/// Avatar evolution channel (`category: evolution`).
///
/// `evolution_questions_ready` (persist:false) → Evolve bubble; user answers
/// via `GET/POST /api/game/evolution/*`. `evolution_complete` (persist:true)
/// → completion card + profile reload (new `avatarVersion`).
abstract final class EvolutionFcmTypes {
  static const questionsReady = 'evolution_questions_ready';
  static const complete = 'evolution_complete';

  /// Pipeline gave up; the question row is back to unanswered server-side.
  static const failed = 'evolution_failed';
  static const category = 'evolution';

  static bool matches(String? type) {
    final t = type?.trim() ?? '';
    return t == questionsReady || t == complete || t == failed;
  }
}

/// Growth channel (`category: growth_points_daily`).
///
/// Phone inbox + Attributes tap. Halo glasses flash uses [HaloActivityTypes]
/// (`activity_signal` / `growth_daily`), not this type.
abstract final class GrowthFcmTypes {
  static const growthPoints = 'growth_points';
  static const growthPointsDaily = 'growth_points_daily';

  /// WebSocket-only, silent: points just added outside the daily job (today
  /// `data.source: halo_wear`, wearing Halo). Plays the "+XP" coin only;
  /// never an inbox row.
  static const growthPointsAwarded = 'growth_points_awarded';

  static bool matches({String? type, String? category}) {
    final t = type?.trim() ?? '';
    final c = category?.trim() ?? '';
    return t == growthPoints || c == growthPointsDaily;
  }
}

/// Retired Story Mode channel (`type: story_mode`). Older builds still get
/// it; this app drops every such message unhandled.
abstract final class StoryFcmTypes {
  static const type = 'story_mode';

  static bool matches(String? type) {
    return (type?.trim() ?? '') == StoryFcmTypes.type;
  }
}

/// Silent Halo realtime activity (glasses-only; not inbox / phone banners).
abstract final class HaloActivityTypes {
  static const activitySignal = 'activity_signal';
  static const categoryHalo = 'halo';
  static const subtypeGrowthDaily = 'growth_daily';
  static const subtypeDailyGrowth = 'daily_growth';

  static bool matches({String? type, String? category, String? target}) {
    final t = type?.trim() ?? '';
    final c = category?.trim() ?? '';
    final tgt = target?.trim() ?? '';
    if (t == activitySignal || c == categoryHalo) {
      return tgt.isEmpty || tgt == categoryHalo;
    }
    return false;
  }

  static bool isGrowthDailySubtype(String? subtype) {
    final s = subtype?.trim().toLowerCase() ?? '';
    return s == subtypeGrowthDaily ||
        s == subtypeDailyGrowth ||
        s == 'growth_points_daily';
  }
}

/// Posts & Chat (`category: "posts"`, noaapi docs/posts-and-chat.md).
/// `post_reply` (to the post's author), `post_daily` and `dm` are pushes
/// shown on Halo (`halo: true` + `halo_text`); the rest are silent map /
/// thread updates. Nested objects may arrive as JSON strings over FCM.
abstract final class PostsFcmTypes {
  static const category = 'posts';
  static const postNew = 'post_new';
  static const postReply = 'post_reply';
  static const postExpired = 'post_expired';
  static const postDaily = 'post_daily';
  static const dm = 'dm';
  static const dmRead = 'dm_read';

  static const Set<String> all = {
    postNew,
    postReply,
    postExpired,
    postDaily,
    dm,
    dmRead,
  };

  /// Pushes a person sees (toast / notification).
  static const Set<String> visible = {postReply, postDaily, dm};

  /// Only with the posts category: `dm` alone is too generic a type.
  static bool matches({String? type, String? category}) {
    return (category?.trim() ?? '') == PostsFcmTypes.category &&
        all.contains(type?.trim() ?? '');
  }

  /// What tells one event from another across push and socket: the DM's,
  /// reply's or post's id. Empty when [flat] is not a posts event.
  static String dedupeId(Map<String, dynamic> flat) {
    final type = flat['type']?.toString().trim() ?? '';
    if (!all.contains(type)) {
      return '';
    }
    String idIn(String key, String field) {
      final value = flat[key];
      if (value is Map) {
        return value[field]?.toString() ?? '';
      }
      final match = RegExp('"$field"\\s*:\\s*"([^"]+)"')
          .firstMatch(value?.toString() ?? '');
      return match?.group(1) ?? '';
    }

    final id = switch (type) {
      dm => idIn('dm', 'dm_id'),
      postReply => idIn('reply', 'reply_id'),
      postNew || postDaily => idIn('post', 'post_id'),
      postExpired => flat['post_id']?.toString() ?? '',
      // Each read is its own event: thread + when.
      dmRead => '${flat['thread_id'] ?? ''}@${flat['read_at'] ?? ''}',
      _ => '',
    };
    return id.isEmpty ? '' : '$type:$id';
  }

  /// The posts talk that already shows this event (`posts:dm:<sender>`,
  /// `posts:thread:<post>`), so its toast can be skipped. Null otherwise.
  static String? talkIdFor(Map<String, dynamic> flat) {
    final type = flat['type']?.toString().trim() ?? '';
    Map? obj(String key) {
      final value = flat[key];
      if (value is Map) {
        return value;
      }
      if (value is String && value.startsWith('{')) {
        try {
          final decoded = jsonDecode(value);
          return decoded is Map ? decoded : null;
        } catch (_) {
          return null;
        }
      }
      return null;
    }

    if (type == dm) {
      final from = obj('dm')?['from'];
      final id = from is Map ? from['user_id']?.toString() ?? '' : '';
      return id.isEmpty ? null : 'posts:dm:$id';
    }
    if (type == postReply) {
      final id = obj('reply')?['post_id']?.toString() ?? '';
      return id.isEmpty ? null : 'posts:thread:$id';
    }
    return null;
  }
}
