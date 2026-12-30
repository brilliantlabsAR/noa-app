import 'package:noa/models/api/user_profile_detail.dart';

/// User-facing copy + behavioral timing for Genesis / Encounter / challenge UI.
///
/// Prefer this over inline strings or magic durations in:
/// `features/overlay/`, `features/game/`, genesis paths in `features/chat/`.
/// Follows the same pattern as [ChatConstants], [AppConstants], etc.
class InteractionConstants {
  InteractionConstants._();

  // ── Genesis ───────────────────────────────────────────────────────────────

  /// Shown while the API is in flight after submitting a Genesis answer.
  static const String genesisHoldOn = 'Hold on';

  /// Shown when genesis is done; backend generates the avatar asynchronously.
  static const String genesisAvatarGeneratingMessage =
      'The forge still burns. Your avatar is crystallizing in the ether. '
      'Return in a few minutes to claim your form.';

  /// Fallback narrator line after the name step when the API omits system_response.
  static const String genesisNameFarewellFallback =
      'A name takes root. The story begins in earnest now.';

  /// Manual text-field hint while answering a Genesis question.
  static const String genesisAnswerHint = 'Type your answer...';

  // ── Name prompt (player whose name was cleared) ──────────────────────────

  /// Callout over the avatar of a player with no name; a tap opens the prompt.
  static const String namePromptCallout = 'I need\na name!';

  /// Its row in the centre list, when other events wait too.
  static const String namePromptEventTitle = 'NAME';
  static const String namePromptEventSubtitle = 'Your avatar needs a name';

  /// The avatar asks a player with no name for a new one.
  static const String namePromptQuestion =
      'Something happened to my name. What should you call me?';

  /// The server refused the name (the same line as avatar setup).
  static const String namePromptRefused =
      "I can't be called that. What else would you like to name me?";

  /// The server could not check the name (the same line as avatar setup).
  static const String namePromptCheckUnavailable =
      "Hmm, I didn't quite catch that. What should my name be?";

  /// The save failed for any other reason (no connection, server error).
  static const String namePromptSaveFailed =
      "That didn't save. Can you tell me again?";

  /// The name was saved.
  static String namePromptSaved(String name) => '$name. I like it.';

  /// Manual text-field hint while answering the name prompt.
  static const String namePromptAnswerHint = 'Type a name...';

  // ── Avatar evolution Q&A (same overlay look as Genesis) ──────────────────

  /// Manual text-field hint while answering an evolution question.
  static const String evolutionAnswerHint = 'Type your answer...';

  /// GET question failed.
  static const String evolutionLoadError =
      'Could not load your evolution questions. Retry or close and try again.';

  /// GET returned no questions (nothing pending yet).
  static const String evolutionNoQuestionsError =
      'No evolution questions yet. Try again soon.';

  /// POST answers failed.
  static const String evolutionSubmitError =
      'Could not send your answers. Retry?';

  /// Avatar callout when the server still reports processing long after the
  /// answers were sent. Tap asks the server again.
  static const String evolutionStaleBadge = 'Still evolving…\ntap to check';

  /// Avatar callout after a failed evolution (instead of "Hey, lets talk").
  static const String evolutionFailedBadge = 'Evolution\nfailed';

  /// White reason bubble on the callout tap after a failed evolution, when the
  /// `evolution_failed` push carried no body (or the push itself was missed).
  static const String evolutionFailedLine =
      'Something went wrong while evolving your avatar.';

  /// "Try again?" card under the reason (same card as the PvP wizard).
  static const String evolutionFailedCardLabel = 'EVOLUTION';
  static const String evolutionTryAgainQuestion = 'Do you want to try again?';
  static const String evolutionTryAgain = '✓  Try again';
  static const String evolutionNotNow = 'Not now';

  /// Callout over the avatar when two or more events need the player — tap
  /// opens the centre list to choose one.
  static const String avatarCalloutChoose = 'Hey, lets \ntalk';

  /// A daily chapter not read yet: the callout over the avatar and its row
  /// in that list. No chapter number, so a new player never feels they
  /// missed most of the story.
  static const String worldChapterCallout = 'Daily chapter';
  static const String worldChapterEventTitle = 'DAILY CHAPTER';

  /// The player's own live post: its row title in that list (the callout
  /// shows the post's own text).
  static const String myPostEventTitle = 'YOUR POST';

  /// Evolution's callout while its question waits, and its rows in that list.
  static const String evolutionCalloutReady = 'Hey, lets \ntalk';
  static const String evolutionEventReady = 'Your avatar wants to talk.';
  static const String evolutionEventFailed =
      'Evolution failed. Tap to try again.';
  static const String evolutionEventComplete = 'Your avatar evolved!';
  static const String evolutionEventEvolving = 'Evolving…';

  /// Overlay coordinator (one overlay at a time): the waiting chip under the
  /// header and the "Leave?" confirm when the user taps it mid-action.
  static String overlayQueueChip(String head, int more) =>
      more > 0 ? '$head  +$more' : head;
  static String overlayLeaveQuestion(String next) =>
      'Leave what you are doing and open $next?';
  static const String overlayLeaveConfirm = 'Leave';
  static const String overlayLeaveCancel = 'Stay';

  /// Callout / picker row that reopens a kept memory-capture transcript.
  /// Over the avatar while a note or a Noa conversation is active and its
  /// transcript was closed with the header X — the way back to it.
  static const String liveTranscriptCallout = 'Live\ntranscripts';
  static const String liveTranscriptTitle = 'LIVE TRANSCRIPTS';
  static const String liveTranscriptSubtitleNote =
      'Capturing — tap to see the live transcript';
  static const String liveTranscriptSubtitleConversation =
      'Talking to Noa — tap to see the transcript';

  /// White bubble after the answers are queued (waiting on `evolution_complete`).
  static const String evolutionSubmittedLine =
      'Your avatar is changing… I will let you know when it is done.';

  /// Completion bubble title when the push carries no title.
  static String evolutionCompleteTitle(int level) =>
      'Level $level Evolution Complete!';

  /// Completion bubble body when the push carries no enhancement phrase.
  static const String evolutionCompleteFallback =
      'Your avatar has evolved into a new form.';

  static const String evolutionRetry = 'Retry';
  static const String evolutionClose = 'Close';

  /// Genesis start failed (non-timeout).
  static const String genesisLoadError =
      'Could not load Genesis right now. Tap Try again in a moment.';

  /// Genesis start / interact wait timed out before first question.
  static const String genesisLoadTimeoutError =
      'That took too long to arrive. Tap Try again — your progress is saved.';

  /// Answer submit timed out waiting for completion push.
  static const String genesisAnswerTimeoutError =
      'That took too long to arrive.\n\n'
      'Your progress should still be on the server — tap Try again.';

  /// Answer submit failed for a non-timeout reason.
  static const String genesisAnswerSubmitError =
      'The connection glitched before we could save that answer.\n\n'
      'Your progress should still be on the server — tap Try again.';

  /// Naming question when no hatch payload / inbox row carries it. Same text
  /// as narrative `genesis_v3_script.py` `scenario_5` (fixed server copy;
  /// step 5 only needs `user_response`), so a missed hatch push never strands
  /// the user on a load error.
  static const String genesisNameScenarioFallback =
      "One problem.\nIt still doesn't know what it's called.\n"
      'What should we name it?';

  /// Hatch name prompt missing scenario payload.
  static const String genesisNamePromptLoadError =
      'We could not load your naming question. '
      'Tap Retry to load it again, or Close and open Avatar Ready from the bell.';

  static const String genesisNamePromptRetry = 'Retry';

  /// Any other Genesis load / submit error: Q1–Q4 cannot be closed, so the
  /// error bubble always carries this way forward (server resume).
  static const String genesisErrorRetry = 'Try again';

  static const String genesisNamePromptClose = 'Close';

  // ── Encounter intro (PvE + PvP shared) ────────────────────────────────────

  /// Template for the challenge-screen headline.
  /// Replace %1 with NPC name, %2 with challenge_name.
  static const String challengeTemplate = '%1 challenges you for a game of %2!';

  /// Headline when the challenge has no name (e.g. a map NPC nudge).
  /// Replace %1 with NPC name.
  static const String challengeTemplateUnnamed = '%1 challenges you!';

  /// Map NPC badge tapped with no invite and the player is out of reach, or
  /// the server refused the start as `too_far` without its own copy.
  /// [meters] is how much closer to walk, when the app knows both points.
  /// Refused NPC start with no server copy (not too_far).
  static const String npcStartRefused = "That encounter can't start right now.";

  /// Refused NPC start as `cooldown` (the player just finished an encounter
  /// with this NPC) with no server copy. Shown under the NPC's name.
  static const String npcCooldownRefused =
      'You just talked. Come back a little later.';

  /// Refused NPC answer with no server copy (`not_your_encounter`).
  static const String encounterAnswerRefused =
      "That answer couldn't be sent to this encounter.";

  /// Second line under a far NPC's name on the map (its name is the first).
  static String npcWalkCloserHint(int meters) =>
      meters > 0 ? 'Walk $meters m closer' : 'Walk closer to talk';

  /// Under the name on another player's NPC card.
  static String npcCreatedBy(String creatorName) => 'Created by $creatorName';

  static String npcWalkCloser(String npcName, {int? meters}) {
    final name = npcName.trim();
    final howFar = meters != null && meters > 0 ? ' $meters m' : '';
    return name.isEmpty
        ? 'Walk$howFar closer to talk'
        : 'Walk$howFar closer to $name to talk';
  }

  /// Accept button label on the challenge screen.
  static const String challengeAccept = 'ACCEPT';

  /// Decline button label on the challenge screen.
  static const String challengeDecline = 'DECLINE';

  /// Shown in the challenge-prompt bubble after the intro line finishes.
  static const String challengeAcceptPromptHint = 'Accept Challenge?';

  /// Hint on the overlay text field after listen ends or on manual entry.
  static const String challengeAcceptManualInputHint = 'Type yes or no...';

  /// Challenge intro line for phone bubble, Halo, and on-device TTS (server copy first).
  static String challengeIntroLine({
    required String opponentName,
    String? challengeDescription,
    String? challengeName,
  }) {
    final desc = challengeDescription?.trim();
    if (desc != null && desc.isNotEmpty) {
      return desc;
    }
    final name = challengeName?.trim();
    if (name == null || name.isEmpty) {
      return challengeTemplateUnnamed.replaceFirst('%1', opponentName);
    }
    return challengeTemplate
        .replaceFirst('%1', opponentName)
        .replaceFirst('%2', name);
  }

  /// Shown when the user declines a challenge.
  static const String challengeDeclined = 'Maybe next time.';

  // ── Combat ────────────────────────────────────────────────────────────────

  static const String moveInputHint = '';

  /// Max wait for a form-fill STT result before manual input.
  static const Duration overlayFormListenTimeout = Duration(seconds: 30);

  /// Max wait for form-fill mic to arm before falling back to manual input.
  static const Duration encounterFormMicArmMax = Duration(seconds: 2);

  /// Brief cinematic hold between combat HUD steps (narrative → next beat).
  static const Duration combatStepBriefHold = Duration(seconds: 2);

  /// Read pause after typewriter when on-device TTS is not speaking the bubble.
  static const Duration cinematicHoldAfterTypingBrief = combatStepBriefHold;

  /// Longer read pause (e.g. reveal taunt) when on-device TTS is not speaking.
  static const Duration cinematicHoldAfterTypingLong = Duration(seconds: 3);

  /// VS intro holds per step (each animation is 0.6–0.7 s). The opponent
  /// reveal holds a little longer. Halo gets the opponent once at accept and
  /// does not follow these steps.
  static const Duration encounterIntroPlayerHold = Duration(milliseconds: 1500);
  static const Duration encounterIntroVsHold = Duration(milliseconds: 1200);
  static const Duration encounterIntroOpponentHold = Duration(
    milliseconds: 1800,
  );

  /// VS intro: delay before showing the VS mark.
  static const Duration encounterVsMarkDelay = Duration(seconds: 3);

  /// VS intro: total sequence budget (player → VS → opponent).
  static const Duration encounterVsSequenceBudget = Duration(seconds: 6);

  /// Delay before TTS / typewriter sync lead-in on cinematic bubbles.
  static const Duration bubbleTtsSyncStartDelay = Duration(milliseconds: 400);

  /// Default typewriter tick when not stretching to a TTS window.
  static const Duration bubbleTypingDefaultTick = Duration(milliseconds: 55);

  /// Fade-in duration for [EncounterCinematicText].
  static const Duration bubbleTypingFadeIn = Duration(milliseconds: 300);

  /// Delay before fade-in for [EncounterCinematicText].
  static const Duration bubbleTypingFadeInDelay = Duration(milliseconds: 100);

  /// Minimum estimated TTS sync window for typewriter stretch.
  static const Duration bubbleTtsSyncWindowMin = Duration(milliseconds: 2000);

  /// Maximum estimated TTS sync window for typewriter stretch.
  static const Duration bubbleTtsSyncWindowMax = Duration(milliseconds: 180000);

  /// Milliseconds of lead + per-character pacing for TTS sync estimates.
  static const int bubbleTtsSyncLeadMs = 500;
  static const int bubbleTtsSyncMsPerChar = 52;

  /// Rough typewriter window so typing ends near TTS playback end.
  ///
  /// [graphemeLength] should be `text.trim().characters.length` at the call site
  /// (keeps this file free of Flutter/`characters` imports).
  static Duration estimateTtsSyncWindowForLength(int graphemeLength) {
    if (graphemeLength <= 0) {
      return bubbleTtsSyncWindowMin;
    }
    final ms = (bubbleTtsSyncLeadMs + graphemeLength * bubbleTtsSyncMsPerChar)
        .clamp(
          bubbleTtsSyncWindowMin.inMilliseconds,
          bubbleTtsSyncWindowMax.inMilliseconds,
        )
        .round();
    return Duration(milliseconds: ms);
  }

  /// Voice / typed accept keywords for challenge Y/N.
  static const List<String> challengeAcceptKeywords = [
    'yes',
    'y',
    'ok',
    'okay',
    'sure',
    'accept',
    'agree',
    'fight',
    "let's go",
    'deal',
    'yep',
    'yup',
    'absolutely',
  ];

  /// Voice / typed decline keywords for challenge Y/N.
  static const List<String> challengeDeclineKeywords = [
    'no',
    'n',
    'decline',
    'reject',
    'pass',
    'nah',
    'nope',
    'never',
  ];

  /// Hint shown while VAS mic is listening for a form-fill answer.
  static const String formListeningHint = 'Listening…';

  // ── PvP waiting ───────────────────────────────────────────────────────────

  /// Clock emoji used in the waiting-for-opponent card.
  static const String waitingClockEmoji = '⏳';

  /// Template: Replace %1 with opponent name.
  static const String waitingForOpponentTemplate = 'Waiting for %1';

  /// Sub-hint below the opponent name in waiting card. A quiz has no turns:
  /// each player answers every round back to back, so the wait ends with
  /// the result, not with "your turn".
  static const String waitingHint = "You'll be notified when the match is over";

  // ── PvP answer clock (30 s window once the other player has finished) ────

  /// Waiting card label while the opponent is on the clock. Replace %1 with
  /// the opponent name.
  static const String pvpClockAnsweringTemplate = '%1 is answering';

  static String pvpClockAnsweringText(String opponentName) {
    final name = opponentName.trim().isNotEmpty
        ? opponentName.trim()
        : unknownOpponentName;
    return pvpClockAnsweringTemplate.replaceFirst('%1', name);
  }

  /// PvP after accept, until the first question arrives (PvP is always a
  /// quiz; the questions are generated when the match starts).
  static const String pvpQuizSettingUp = 'Setting up your trivia battle…';

  /// The questions never came: the match is unplayable, say so and close.
  static const String pvpQuizSetupFailed =
      "This match couldn't be set up. Please try again later.";
  static const String pvpQuizSetupClose = 'Close';

  /// Under the opponent's countdown on the waiting card. Replace %1 with
  /// the opponent name.
  static const String pvpClockOpponentHintTemplate =
      'Time left for %1 to answer. The result comes when it runs out.';

  static String pvpClockOpponentHint(String opponentName) {
    final name = opponentName.trim().isNotEmpty
        ? opponentName.trim()
        : unknownOpponentName;
    return pvpClockOpponentHintTemplate.replaceFirst('%1', name);
  }

  /// Over the question while the viewer is on the clock (covers all their
  /// remaining questions; it does not reset between them).
  static const String pvpClockYourTurnLabel = "Clock's ticking";

  /// Replaces the clock label at zero; the buttons are disabled and the
  /// result push (or a re-read) settles the match.
  static const String pvpClockTimesUp = "Time's up";

  /// Under the WIN / LOSE badge only when the match ended on the answer
  /// clock (the push says the same). Replace %1 with the opponent's name.
  static const String pvpResultTimeoutWin = '%1 ran out of time. You win!';
  static const String pvpResultTimeoutLoss = "Time's up! %1 wins this one.";

  /// Under the question once the clock ran out, until the result arrives.
  static const String pvpClockTimesUpHint = 'Waiting for the result…';

  /// Phone bubble while challenger waits for defender's first move (no clock
  /// running; see [pvpClockAnsweringText] when one is).
  static String pvpWaitingDisplayText(String opponentName) {
    final name = opponentName.trim().isNotEmpty
        ? opponentName.trim()
        : unknownOpponentName;
    final waitLine = waitingForOpponentTemplate.replaceFirst('%1', name);
    return '$waitingClockEmoji $waitLine\n\n$waitingHint';
  }

  // ── VS animation labels ───────────────────────────────────────────────────

  /// Label between player and opponent name in the VS intro.
  static const String vsLabel = 'VS';

  /// Default name when player data is unavailable.
  static const String unknownPlayerName = UserProfileDetail.defaultDisplayName;

  /// Default name when opponent data is unavailable.
  static const String unknownOpponentName = 'Opponent';

  // ── Round labels ──────────────────────────────────────────────────────────

  /// Template for round badge. Replace %1 with round number.
  static const String roundLabelTemplate = 'ROUND %1';

  // ── Outcome ───────────────────────────────────────────────────────────────

  /// Shown when the player wins.
  static const String victoryHeadline = 'VICTORY';

  /// Shown when the player loses.
  static const String defeatHeadline = 'DEFEAT';

  /// Fallback victory story text.
  static const String victoryFallback = 'Congratulations on your victory!';

  /// Fallback defeat story text.
  static const String defeatFallback = 'Better luck next time!';

  /// Tap-to-continue hint on the outcome screen.
  static const String tapToContinue = 'Tap to continue';

  // ── Close / navigation ────────────────────────────────────────────────────

  /// Tooltip for the close/dismiss button on all encounter overlays.
  static const String closeTooltip = 'Close';

  // ── Halo display ──────────────────────────────────────────────────────────

  /// Text shown on the Halo glasses when returning to listening/capturing mode
  /// after an encounter, genesis, or any overlay closes.
  static const String listeningPrompt = 'Say Hey Noa';

  /// Shown on Halo while a mini-app graph node is capturing speech (STT / mic).
  static const String sttListeningPrompt = 'Listening...';

  /// First line on Halo when a mini-app run starts (name on second line).
  static const String miniAppRunningLabel = 'App running';

  // ── LiveKit agent RPC (on-device TTS when VAD + TTS models are ready) ─────

  /// Spoken when the LiveKit agent participant is missing (user message may not
  /// be processed). Keeps the user from thinking the app is broken.
  static const String agentParticipantUnavailableTts =
      "Noa's assistant isn't available right now. Give it a moment, then try again.";

  /// Already downloaded on-device model, but Spoken when RPC runs while the room is not connected.
  static const String agentConnectionUnavailableTts =
      "I'm not connected to Noa yet. Please wait a moment and try again.";

  /// Spoken for other agent RPC failures during an active conversation turn.
  static const String agentRpcUnavailableTts =
      "I couldn't reach Noa's assistant. Please try again.";

  /// Text shown on the Halo display when listening for yes/no on the
  /// accept-challenge prompt. Must match the bubble hint [challengeAcceptPromptHint]
  /// so both phone and glasses show the same instruction.

  // ── Challenge wizard ──────────────────────────────────────────────────────

  /// The whole PvP challenge: one card, nothing to type. Replace %1 with
  /// opponent name.
  static const String wizardQuizConfirm = 'Challenge %1 to a trivia battle';

  /// Label above [wizardQuizConfirm].
  static const String wizardQuizLabel = 'TRIVIA BATTLE';

  /// Quiz card buttons.
  static const String wizardQuizSend = '✓  Send challenge';
  static const String wizardQuizCancel = 'Cancel';

  /// Shown when a game async job is accepted but the completion push does not
  /// arrive in time. Replace %1 with the opponent name (e.g. Binky).
  /// Non-combat trivia verdict above the NPC's reply (only when the question
  /// had a right answer).
  static const String nonCombatAnswerCorrect = 'Correct!';

  static String nonCombatAnswerWrong(String? correctOption) {
    final option = correctOption?.trim() ?? '';
    return option.isEmpty ? 'Not quite' : 'Not quite — it was $option';
  }

  /// PvP match can no longer be played (turn conflict `match_over` /
  /// `session_closed` / `challenge_not_playable`) and the event had no body.
  static const String pvpMatchClosedMessage = 'This match has already ended.';

  /// `npc_encounter_closed`: the NPC was taken down mid-encounter.
  static const String npcUnavailableMessage =
      "This character isn't available any more.";

  /// A block (either side) ended the match on this phone. Neutral on
  /// purpose: never tells a player they were blocked.
  static const String pvpMatchEndedMessage = 'This match has ended.';

  /// `challenge_cancelled` without a push body.
  static const String pvpChallengeCancelledMessage =
      'This challenge was cancelled.';

  /// NPC challenge push tapped after its `expires_at` — the NPC is back to
  /// the normal walk-up rule.
  static const String npcChallengeExpiredMessage =
      'That challenge expired. Walk up to them on the map to play.';

  /// `challenge_expired` without a push body.
  static const String pvpChallengeExpiredMessage =
      'This challenge expired before it was accepted.';

  static const String gameFcmTimeoutMessage =
      "Everything’s in progress 🚀\nNo need to wait here — we’ll let you know once it’s ready.";

  /// Shown in the narrative bubble when the server enqueues OK but sends
  /// `type: error` instead of a success completion push (PvE / PvP / non-combat).
  static const String gameFcmServerErrorMessage =
      'Something went wrong on our side. Please try your move again.';

  /// Non-combat estimate question (`grading_mode: estimate`): appended to the
  /// prompt so the player answers in the unit the server grades in. %1 = unit.
  static const String nonCombatEstimateUnitHint = '(Answer in %1.)';

  /// Move input placeholder when the server sends an empty `prompt` (profile
  /// questions do on purpose: the bubble already ends on the question).
  static const String encounterMoveDefaultHint = 'Type your reply';

  /// `interaction_type` of a player-made NPC's encounter: its creator's
  /// message, delivered as written. Nothing to answer.
  static const String playerNpcMessageType = 'message';

  /// `interaction_type` of an advice ask: another player's freed shadow asks
  /// for advice for someone else. One free-text answer, no right or wrong.
  static const String adviceType = 'advice';

  /// Headline for an advice ask (same words as its push).
  static String adviceIntro(String npcName) =>
      '$npcName needs your advice for another player';

  // Halo lines end with an emoji Halo's script draws as a pixel icon (the
  // font has none): ⚔️ and 👋 below.

  /// Halo, over a PvP challenger's avatar when their challenge arrives.
  static String pvpChallengeHalo(String name) => name.isEmpty
      ? 'New challenge \u2694\uFE0F'
      : '$name challenges you \u2694\uFE0F';

  /// Halo, over an NPC's avatar when it reaches out: a wave, no words.
  static const String npcInviteHalo = '\u{1F44B}';

  /// The one button under a player NPC's message.
  static const String playerNpcMessageClose = 'Close';

  /// Error shown when the /challenge/create API fails.
  static const String wizardSendError = 'Failed to send. Please try again.';

  /// Confirmation bubble text on successful send.
  static const String wizardChallengeSent = '✓ CHALLENGE SENT!';

  /// Label inside the AI suggestion card.
  static const String wizardAiSuggestionLabel = 'AI SUGGESTION';

  /// Primary action button on the suggestion card.
  static const String wizardUseSuggestion = '✓  Use this';

  /// Secondary action button on the suggestion card.
  static const String wizardEditSuggestion = '✎  Edit';

  // ── Notification / resume errors ──────────────────────────────────────────

  /// PvE invite / encounter tap failed to open the flow.
  static const String encounterOpenFromNotificationError =
      'Could not open that encounter. Try again from notifications.';

  /// Silent PvP inbox / FCM tap failed to resume mid-match.
  static const String pvpResumeFromNotificationError =
      'Could not resume that challenge. Try again from notifications.';

  /// Non-combat opener missing / empty after session start.
  static const String nonCombatSceneLoadError =
      "Couldn't load that encounter. Try again.";

  /// Friend-request tap saved relationship but could not show the sheet yet.
  static const String friendRequestSavedOpenNotifications =
      'Friend request saved — open notifications to respond.';
}
