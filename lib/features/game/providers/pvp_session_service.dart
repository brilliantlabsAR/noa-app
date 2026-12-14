import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/friends_repository.dart';
import 'package:noa/core/utils/quota_api_error.dart';
import 'package:noa/core/constants/avatar_constants.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/providers/pvp_matches_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/map_presence_provider.dart';
import 'package:noa/features/world/providers/users_discover_provider.dart';
import 'package:noa/models/friend_search_user.dart';
import 'package:noa/models/game/encounter_models.dart';
import 'package:noa/services/game/pvp_bootstrap_payload.dart';
import 'package:noa/services/game/pve_session_fields.dart';
import 'package:noa/services/game/pvp_session_fields.dart';
import 'package:noa/services/game_gateway_service.dart';

/// Service that handles PvP challenge acceptance / challenger join flows, then
/// feeds the PvP session into [EncounterController] the same way
/// [NonCombatPveSessionService] does for NPCs — one unified encounter UI.
class PvpSessionService {
  final Ref _ref;
  final _log = Logger('PvpSessionService');

  PvpSessionService(this._ref);

  // ─── Entry points ───────────────────────────────────────────────────────────

  /// Defender incoming challenge — bootstrap from inbox/FCM payload only.
  Future<bool> beginChallengeFromInboxPayload({
    required String challengeId,
    String? challengerId,
    String? challengerName,
    String? challengerAvatarUrl,
    String? challengeDescription,
    String? carryoverText,
  }) async {
    if (challengeId.isEmpty) {
      return false;
    }
    try {
      final resolvedChallengerId = challengerId?.trim() ?? '';
      if (resolvedChallengerId.isEmpty) {
        _log.warning('beginChallengeFromInboxPayload: missing challenger_id');
        return false;
      }

      final challenge = <String, dynamic>{
        'challenge_id': challengeId,
        'challenger_id': resolvedChallengerId,
      };
      final opponentName = challengerName?.trim().isNotEmpty == true
          ? challengerName!.trim()
          : 'Challenger';
      final description = challengeDescription?.trim();
      final avatarUrl = await _opponentAvatar(
        resolvedChallengerId,
        fromPush: challengerAvatarUrl,
      );

      final stubOpponent = EncounterOpponent(
        name: opponentName.isNotEmpty ? opponentName : 'Challenger',
        animal: null,
        emoji: null,
        challengeName: pvpString(challenge, 'challenge_name'),
        challengeDescription: description,
        introDialogue: null,
        imageUrl: avatarUrl,
        openerDialogue: carryoverText?.trim().isNotEmpty == true
            ? carryoverText!.trim()
            : null,
      );
      final stubPayload = EncounterPayload(
        userId: null,
        opponent: stubOpponent,
      );

      return await _ref
          .read(encounterControllerProvider.notifier)
          .beginEncounter(
            stubPayload,
            isPvp: true,
            pvpChallengeId: challengeId,
            pvpOpponentId: resolvedChallengerId,
            autoAccept: false,
            force: true,
          );
    } catch (e) {
      _log.warning('beginChallengeFromInboxPayload failed: $e');
      return false;
    }
  }

  /// Challenger joins after being notified that their challenge was accepted.
  ///
  /// Defender goes first in every game, so the challenger starts in
  /// [waitingForOpponent] — no intro-chat flow needed.
  Future<bool> joinAsChallenger({
    required String pvpSessionId,
    required String opponentId,
    required String opponentName,
    String? challengeId,
    String? defenderAvatarUrl,
    String? carryoverText,
    String? challengeDescription,
  }) async {
    _log.info(
      'joinAsChallenger: session=$pvpSessionId, opp=$opponentId — will wait for defender',
    );
    if (challengeId == null || challengeId.isEmpty) {
      _log.warning('joinAsChallenger: missing challenge_id');
      return false;
    }
    try {
      final resolvedDescription =
          challengeDescription?.trim().isNotEmpty == true
          ? challengeDescription!.trim()
          : null;
      final resolvedCarryover = carryoverText?.trim().isNotEmpty == true
          ? carryoverText!.trim()
          : null;
      final flat = normalizePvpInboxPayload({
        'challenge_id': challengeId,
        'session_id': pvpSessionId,
        'defender_id': opponentId,
        'carryover_text': ?resolvedCarryover,
        'challenge_description': ?resolvedDescription,
        'defender_avatar': ?defenderAvatarUrl,
      });
      final data = pvpSyntheticSessionFromFlat(
        challengeId: challengeId,
        sessionId: pvpSessionId,
        flat: flat,
        opponentName: opponentName,
        opponentAvatarUrl: defenderAvatarUrl,
        isDefender: false,
      );
      final opening = pvpJsonObject(data, 'opening') ?? {};
      final payload = _buildPayloadFromOpening(
        sessionData: data,
        scenario: opening,
        opponentName: opponentName,
        sessionId: pvpSessionId,
        opener: pvpString(opening, 'opener') ?? pvpString(data, 'opener'),
        carryoverText: pvpString(data, 'carryover_text'),
        // Keep the accepter's avatar from the push (the synthetic session has
        // no avatars block, so the resolver alone returns the embryo).
        opponentAvatarUrl: await _opponentAvatar(
          opponentId,
          fromPush: resolvePvpOpponentAvatarUrl(
            data,
            isDefender: false,
            inboxOpponentAvatarUrl: defenderAvatarUrl,
          ),
        ),
      );

      // The defender plays first — challenger just waits in the waiting screen.
      final controller = _ref.read(encounterControllerProvider.notifier);
      await controller.beginPvpWaitingState(
        payload: payload,
        sessionId: pvpSessionId,
        opponentId: opponentId,
        challengeId: challengeId,
        openerNarrative:
            pvpString(opening, 'opener') ?? pvpString(data, 'opener'),
      );
      return true;
    } on GameGatewayException catch (e) {
      _log.warning('joinAsChallenger failed: $e');
      return false;
    } catch (e) {
      _log.warning('joinAsChallenger unexpected error: $e');
      showGameQuotaErrorIfNeeded(e, _ref);
      return false;
    }
  }

  /// Resume from inbox/FCM [challenge_turn] payload (no challenge GET).
  Future<bool> resumeChallengeFromInboxPayload({
    required String challengeId,
    required String sessionId,
    Map<String, dynamic>? inboxFlat,
    String? narrative,
    String? carryoverText,
    String? challengerAvatar,
    String? defenderAvatar,
    String? responderName,
    int? round,
  }) async {
    final flat = normalizePvpInboxPayload({
      ...?inboxFlat,
      'challenge_id': challengeId,
      'session_id': sessionId,
      'narrative': ?narrative,
      'carryover_text': ?carryoverText,
      'challenger_avatar': ?challengerAvatar,
      'defender_avatar': ?defenderAvatar,
      'responder_name': ?responderName,
      'round': ?round,
    });

    if (!pvpFlatHasTurnResumeBootstrap(flat)) {
      _log.warning(
        'resumeChallengeFromInboxPayload: missing challenge_id or session_id',
      );
      return false;
    }

    final enc = _ref.read(encounterControllerProvider);
    final currentUserId = _ref.read(userIdProvider) ?? '';
    final challengerId = pvpString(flat, 'challenger_id') ?? '';
    final defenderId = pvpString(flat, 'defender_id') ?? '';
    final isDefender =
        currentUserId.isNotEmpty &&
        defenderId.isNotEmpty &&
        currentUserId == defenderId;

    var opponentId = enc.pvpOpponentId ?? '';
    if (opponentId.isEmpty &&
        challengerId.isNotEmpty &&
        defenderId.isNotEmpty) {
      opponentId = isDefender ? challengerId : defenderId;
    }

    final resolvedNarrative = narrative?.trim().isNotEmpty == true
        ? narrative!.trim()
        : pvpString(flat, 'narrative') ?? pvpString(flat, 'body');
    // Pick the other side's name/avatar by the viewer's id: `opponent_avatar_url`
    // from [expandPvpInboxAvatars] is challenger-first and `responder_name` is
    // round-relative, so neither is viewer-relative on its own.
    final isChallenger =
        currentUserId.isNotEmpty &&
        challengerId.isNotEmpty &&
        currentUserId == challengerId;
    final String? sideOpponentName = isDefender
        ? pvpString(flat, 'challenger_name')
        : isChallenger
        ? pvpString(flat, 'defender_name')
        : null;
    final String? sideOpponentAvatar = isDefender
        ? pvpChallengerAvatarFromResponse(flat)
        : isChallenger
        ? pvpDefenderAvatarFromResponse(flat)
        : null;
    // `opponent_name` on PvP pushes is viewer-relative (game service
    // `turn_fields` view). `responder_name` names the round's responder — on
    // some pushes that is the viewer — so it must not replace the name already
    // on screen for a live resume of the same challenge.
    final liveName = enc.pvpChallengeId == challengeId
        ? enc.data?.opponent.name
        : null;
    final resolvedOpponentName =
        pvpString(flat, 'opponent_name') ??
        sideOpponentName ??
        ((liveName?.trim().isNotEmpty ?? false) ? liveName : null) ??
        responderName ??
        enc.data?.opponent.name ??
        'Opponent';
    final opponentAvatarUrl = await _opponentAvatar(
      opponentId,
      fromPush: resolvePvpOpponentAvatarUrl(
        flat,
        isDefender: isDefender,
        inboxOpponentAvatarUrl:
            sideOpponentAvatar ?? pvpString(flat, 'opponent_avatar_url'),
      ),
      liveAvatar: enc.pvpChallengeId == challengeId
          ? enc.data?.opponent.imageUrl
          : null,
    );

    final data = pvpSyntheticSessionFromFlat(
      challengeId: challengeId,
      sessionId: sessionId,
      flat: flat,
      opponentName: resolvedOpponentName,
      opponentAvatarUrl: opponentAvatarUrl,
      isDefender: isDefender,
    );
    final roundIndex = ((round ?? pvpInt(flat, 'round') ?? 1) - 1).clamp(0, 99);
    final resolvedCarryover = carryoverText?.trim().isNotEmpty == true
        ? carryoverText!.trim()
        : pvpString(flat, 'carryover_text');
    final prompt = pveString(flat, 'prompt');
    // The synthetic session has no `scenario` block: without the scene passed
    // in, `openerDialogue` is the prompt alone — and after the Y/N intro
    // `_startCombat` seeds the first bubble from it ("How do you respond?"
    // with no scene or opponent move).
    final payload = _buildPayloadFromOpening(
      sessionData: data,
      scenario: pvpJsonObject(data, 'scenario') ?? {},
      opponentName: resolvedOpponentName,
      sessionId: sessionId,
      carryoverText: resolvedCarryover,
      opponentAvatarUrl: opponentAvatarUrl,
    );
    final opponentWhitePrompt =
        roundIndex > 0 && (resolvedNarrative?.trim().isNotEmpty ?? false)
        ? pvpBubbleText(carryover: resolvedCarryover)
        : _buildWhitePrompt(carryoverText: resolvedCarryover, prompt: prompt);
    final controller = _ref.read(encounterControllerProvider.notifier);
    await controller.beginPvpTurnState(
      payload: payload,
      sessionId: sessionId,
      opponentId: opponentId,
      challengeId: challengeId,
      pvpContextNarrative: resolvedNarrative,
      opponentNarrative: opponentWhitePrompt,
      movePrompt: prompt,
      roundIndex: roundIndex,
      showIntroScreen: true,
      serverRound: round ?? pvpInt(flat, 'round'),
      serverPhase: pvpTurnPhase(flat),
    );
    return true;
  }

  /// Idempotent guard if [pvp_challenge_accepted] FCM races tap-accept (backend
  /// dedupes notifications; this avoids a second intro pipeline on the client).
  bool _pvpAcceptFlowAlreadyActive(String challengeId) {
    final enc = _ref.read(encounterControllerProvider);
    if (enc.pvpChallengeId != challengeId) {
      return false;
    }
    if (enc.isPendingLoad) {
      return true;
    }
    if (enc.status == EncounterStatus.combat) {
      return true;
    }
    if (enc.combatStep == EncounterCombatStep.waitingForOpponent) {
      return true;
    }
    if (enc.status == EncounterStatus.introPrompt &&
        enc.chatPhase != null &&
        enc.chatPhase != EncounterChatPhase.challengePrompt) {
      return true;
    }
    return false;
  }

  /// Resume defender accept after missed silent [pvp_challenge_accepted] FCM.
  Future<bool> acceptChallengeFromSignal({
    required String challengeId,
    String? sessionId,
    Map<String, dynamic>? inboxPayload,
  }) async {
    final resolvedSessionId = sessionId ?? '';
    if (resolvedSessionId.isEmpty) {
      _log.warning('acceptChallengeFromSignal: missing session_id');
      return false;
    }
    if (_pvpAcceptFlowAlreadyActive(challengeId)) {
      _log.info(
        'acceptChallengeFromSignal: skip bootstrap — accept/intro already '
        'active for $challengeId',
      );
      return true;
    }
    try {
      final enc = _ref.read(encounterControllerProvider);
      final flat = normalizePvpInboxPayload({
        ...?inboxPayload,
        'challenge_id': challengeId,
        'session_id': resolvedSessionId,
      });
      final sessionData = pvpSyntheticSessionFromFlat(
        challengeId: challengeId,
        sessionId: resolvedSessionId,
        flat: flat,
        opponentName: enc.data?.opponent.name ?? 'Challenger',
        opponentAvatarUrl: enc.data?.opponent.imageUrl,
        isDefender: true,
      );
      final defenderId = pvpDefenderIdFromResponse(sessionData) ?? '';
      final challengerId = pvpChallengerIdFromResponse(sessionData) ?? '';
      final opponentId = enc.pvpOpponentId ?? challengerId;
      final opponentName =
          enc.data?.opponent.name ??
          pvpChallengerNameFromResponse(sessionData) ??
          'Challenger';
      final opening = pvpJsonObject(sessionData, 'opening') ?? {};
      final payload = _buildPayloadFromOpening(
        sessionData: sessionData,
        scenario: opening,
        opponentName: opponentName,
        sessionId: resolvedSessionId,
        opener:
            pvpString(opening, 'opener') ?? pvpString(sessionData, 'opener'),
        carryoverText: pvpString(sessionData, 'carryover_text'),
        opponentAvatarUrl: await _opponentAvatar(
          opponentId.isNotEmpty ? opponentId : defenderId,
          fromPush: resolvePvpOpponentAvatarUrl(
            sessionData,
            isDefender: true,
            inboxOpponentAvatarUrl: enc.data?.opponent.imageUrl,
          ),
        ),
      );
      return await _beginEncounter(
        payload: payload,
        sessionId: resolvedSessionId,
        opponentId: opponentId.isNotEmpty ? opponentId : defenderId,
        challengeId: challengeId,
        turnFlat: flat,
        movePrompt:
            pveString(sessionData, 'prompt') ?? pveString(opening, 'prompt'),
      );
    } catch (e) {
      _log.warning('acceptChallengeFromSignal failed: $e');
      return false;
    }
  }

  /// Signal-only resume when opponent submitted (payload-first).
  Future<bool> resumeChallengeFromSignal({
    required String challengeId,
    String? sessionId,
    Map<String, dynamic>? inboxPayload,
  }) async {
    final currentState = _ref.read(encounterControllerProvider);
    if (currentState.status != EncounterStatus.combat ||
        currentState.combatStep != EncounterCombatStep.waitingForOpponent ||
        currentState.pvpChallengeId != challengeId) {
      _log.fine(
        'resumeChallengeFromSignal: skipped — not waiting on $challengeId',
      );
      return false;
    }
    final resolvedSessionId = sessionId ?? currentState.encounterId ?? '';
    if (resolvedSessionId.isEmpty) {
      _log.warning('resumeChallengeFromSignal: missing session_id');
      return false;
    }
    final flat = normalizePvpInboxPayload({
      ...?inboxPayload,
      'challenge_id': challengeId,
      'session_id': resolvedSessionId,
    });
    return resumeChallengeFromInboxPayload(
      challengeId: challengeId,
      sessionId: resolvedSessionId,
      inboxFlat: flat,
      narrative: pvpString(flat, 'narrative'),
      carryoverText: pvpString(flat, 'carryover_text'),
      challengerAvatar: pvpString(flat, 'challenger_avatar'),
      defenderAvatar: pvpString(flat, 'defender_avatar'),
      responderName: pvpString(flat, 'responder_name'),
      round: pvpInt(flat, 'round') ?? pvpInt(flat, 'round_number'),
    );
  }

  /// Opponent avatar for a result opened from a push or the inbox. The quiz
  /// `challenge_result` push carries `opponent_id` but no `avatars` block,
  /// so on its own it resolved to the embryo.
  Future<String> resultOpponentAvatar(
    Map<String, dynamic> flat, {
    String? knownAvatar,
  }) {
    final normalized = normalizePvpInboxPayload(flat);
    return _opponentAvatar(
      pvpString(normalized, 'opponent_id') ?? '',
      fromPush: pvpString(normalized, 'opponent_avatar_url'),
      liveAvatar: knownAvatar,
    );
  }

  /// Opponent avatar for any PvP screen. The server's keys always win; only
  /// when the push has none (quiz `challenge_turn` has no `avatars` block) do
  /// we use what the app already has, biggest image first:
  /// map (full file) → match on screen → `GET /api/users/{id}/` (256 px) →
  /// friends / search lists (128 px). The embryo only when all are empty.
  Future<String> _opponentAvatar(
    String opponentId, {
    String? fromPush,
    String? liveAvatar,
  }) async {
    if (_isRealAvatar(fromPush)) {
      return fromPush!.trim();
    }
    final onMap = _avatarIn(
      opponentId,
      _ref.read(mapPresenceProvider.exists)
          ? _ref.read(mapPresenceProvider).users
          : const <FriendSearchUser>[],
    );
    if (onMap != null) {
      return onMap;
    }
    if (_isRealAvatar(liveAvatar)) {
      return liveAvatar!.trim();
    }
    final fetched = await _fetchOpponentAvatar(opponentId);
    if (fetched != null) {
      return fetched;
    }
    final listed = _avatarIn(opponentId, [
      if (_ref.read(pvpFriendsProvider.exists))
        ...(_ref.read(pvpFriendsProvider).value ?? const []),
      if (_ref.read(usersDiscoverProvider.exists))
        ...(_ref.read(usersDiscoverProvider).value ?? const []),
    ]);
    return pvpAvatarUrlOrDefault(listed);
  }

  static bool _isRealAvatar(String? url) {
    final trimmed = url?.trim() ?? '';
    return trimmed.isNotEmpty &&
        trimmed != AvatarConstants.pvcNpcDefaultAvatarAsset;
  }

  static String? _avatarIn(String userId, Iterable<FriendSearchUser> users) {
    if (userId.isEmpty) {
      return null;
    }
    for (final user in users) {
      final avatar = user.avatar?.trim() ?? '';
      if (user.userId == userId && avatar.isNotEmpty) {
        return avatar;
      }
    }
    return null;
  }

  final Map<String, String> _fetchedAvatars = {};

  /// `GET /api/users/{id}/`, once per opponent, short timeout — a slow or
  /// failed fetch must not hold the match screen.
  Future<String?> _fetchOpponentAvatar(String opponentId) async {
    if (opponentId.isEmpty) {
      return null;
    }
    final cached = _fetchedAvatars[opponentId];
    if (cached != null) {
      return cached;
    }
    try {
      final user = await _ref
          .read(friendsRepositoryProvider)
          .fetchDiscoverUser(opponentId)
          .timeout(const Duration(seconds: 3));
      final avatar = user.avatar?.trim() ?? '';
      if (avatar.isEmpty) {
        return null;
      }
      _fetchedAvatars[opponentId] = avatar;
      return avatar;
    } catch (e) {
      _log.fine('[PVP] opponent avatar fetch failed for $opponentId: $e');
      return null;
    }
  }

  String? _buildWhitePrompt({String? carryoverText, String? prompt}) {
    final bubble = pvpBubbleText(carryover: carryoverText);
    return bubble.isEmpty ? null : bubble;
  }

  /// Build an [EncounterPayload] from the PvP session opening block.
  ///
  /// [opener]       — the combined opener field (backend merges scenario_text +
  ///                  first_move_narrative). Use this; do NOT use scenario_text
  ///                  or first_move_narrative directly (API rule 14).
  /// [carryoverText]— context seed for Round 1.
  EncounterPayload _buildPayloadFromOpening({
    required Map<String, dynamic> sessionData,
    required Map<String, dynamic> scenario,
    required String opponentName,
    required String sessionId,
    String? opener, // primary: top-level opener from API response
    String?
    carryoverText, // primary: top-level carryover_text from API response
    String? opponentAvatarUrl,
  }) {
    final challenge = pvpJsonObject(sessionData, 'challenge');

    final resolvedCarryover = carryoverText?.trim().isNotEmpty == true
        ? carryoverText!
        : pvpString(scenario, 'carryover_text') ?? '';

    final resolvedOpener = opener?.trim().isNotEmpty == true
        ? opener!
        : pvpString(scenario, 'opener') ??
              (resolvedCarryover.isNotEmpty ? resolvedCarryover : '');

    final openerDialogue = pvpBubbleText(carryover: resolvedOpener);

    // PvP pushes rarely include challenge_name — do not invent a title from names.
    final challengeName = pvpString(challenge ?? {}, 'challenge_name');
    final challengeDescription = pvpString(
      challenge ?? {},
      'challenge_description',
    );
    final profile = pvpJsonObject(sessionData, 'profile') ?? {};

    final avatarUrl = pvpAvatarUrlOrDefault(
      opponentAvatarUrl ?? pvpString(profile, 'image_url'),
    );
    final opponent = EncounterOpponent(
      name: pvpString(profile, 'name') ?? opponentName,
      animal: null,
      emoji: null,
      challengeName: challengeName,
      challengeDescription: challengeDescription,
      introDialogue: null,
      openerDialogue: openerDialogue,
      imageUrl: avatarUrl,
      poses: EncounterOpponent.posesFromJson(
        profile['avatar_poses'] ?? profile['avatarPoses'] ?? profile['poses'],
      ),
    );

    return EncounterPayload(userId: null, opponent: opponent);
  }

  /// Feed the payload into the [EncounterController] as a PvP session.
  Future<bool> _beginEncounter({
    required EncounterPayload payload,
    required String sessionId,
    required String opponentId,
    String? challengeId,
    Map<String, dynamic>? turnFlat,
    String? movePrompt,
  }) async {
    final controller = _ref.read(encounterControllerProvider.notifier);
    // `prompt` is the move placeholder only, never bubble text — note it
    // before beginEncounter, as the PvC path does.
    controller.noteCurrentMovePrompt(movePrompt);
    final started = await controller.beginEncounter(
      payload,
      encounterId: sessionId,
      isPvp: true,
      pvpOpponentId: opponentId,
      pvpChallengeId: challengeId,
      force: true,
      // autoAccept: true skips challenge prompt and runs the standard intro
      // sequence (player avatar+name → VS → opponent avatar+name).
      autoAccept: true,
    );
    if (started) {
      unawaited(controller.checkPvpQuiz(challengeId));
    }
    return started;
  }
}

final pvpSessionServiceProvider = Provider<PvpSessionService>(
  (ref) => PvpSessionService(ref),
);
