import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';

/// First-run guide after the tours, Genesis Q1–Q4 and Halo/phone setup.
///
/// Order is fixed: talk to Noa → save a voice note → wait for the hatch →
/// (hatch + naming run elsewhere) → "tutorial finished" ([meetNpc]) → done
/// after the first NPC talk. Persisted by name — append only, never
/// reorder.
enum FirstRunGuideStep {
  /// Not started yet (setup or Genesis still running).
  none,
  talkToNoa,
  voiceNote,

  /// Guide finished; hatch + naming may take the screen.
  awaitHatch,

  /// Named — "tutorial finished" bubble with [Got it]: 👾 and how to talk
  /// to Noa. Waits for the page tours on old-order accounts.
  meetNpc,
  done,

  /// Retired: "Got it" on [meetNpc] used to wait here for a first NPC talk.
  /// Kept so saved steps parse; loaded as [done].
  meetNpcLater,

  /// Short first run only, right after naming: "tap 🛠️ to see MiniApps".
  /// Done when the user reaches MiniApps (or taps Next); [meetNpc] follows.
  miniApps;

  static FirstRunGuideStep fromName(String? raw) {
    for (final step in values) {
      if (step.name == raw) {
        return step;
      }
    }
    return none;
  }

  /// Hatch + naming may auto-start once the guide lets go of the bubble.
  bool get allowsHatch =>
      this == awaitHatch ||
      this == miniApps ||
      this == meetNpc ||
      this == meetNpcLater ||
      this == done;

  /// Waiting for the first NPC talk (bubble shown or dismissed).
  bool get awaitsNpcTalk => this == meetNpc || this == meetNpcLater;

  /// Steps that teach while the avatar is still hatching.
  bool get isHatchWaitLesson => this == talkToNoa || this == voiceNote;

  /// Steps that offer "Next" after [FirstRunGuideTiming.offerNextAfter].
  bool get offersNextAfterDwell => isHatchWaitLesson || this == miniApps;

  /// Every step the hatch can still be running (or failing) under.
  bool get waitsOnHatch => isHatchWaitLesson || this == awaitHatch;
}

/// Tuning for the first-run guide. Timers here always end on their own.
abstract final class FirstRunGuideTiming {
  /// A lesson that did not complete offers "Next" after this long, so a dead
  /// voice session or a missing Halo can never strand the user.
  static const Duration offerNextAfter = Duration(seconds: 45);

  /// Noa's reply stays readable this long before the guide speaks over it.
  static const Duration readReplyFor = Duration(seconds: 8);

  /// Noa replies in [FirstRunGuideStep.talkToNoa] before the guide explains
  /// how to end a conversation (the chat itself never ends the lesson early).
  static const int talkRepliesBeforeEndHint = 2;

  /// Guide bubble steps aside while a chat message is this fresh.
  static const Duration chatRecentFor = Duration(seconds: 20);

  /// Profile re-check while waiting on the hatch (covers a missed push).
  static const Duration hatchPollEvery = Duration(seconds: 30);

  /// After this long say the hatch is slow and drop to [hatchPollSlowEvery].
  static const Duration hatchPollMax = Duration(minutes: 10);

  /// Keeps checking after [hatchPollMax] — a missed push must still land.
  static const Duration hatchPollSlowEvery = Duration(minutes: 2);
}

class FirstRunGuideState {
  const FirstRunGuideState({
    this.step = FirstRunGuideStep.none,
    this.hydrated = false,
    this.offerNext = false,
    this.chatRecent = false,
    this.noteActive = false,
    this.hatchSlow = false,
    this.hatchFailed = false,
    this.hatchRefusal,
    this.talkEndHint = false,
  });

  final FirstRunGuideStep step;
  final bool hydrated;

  /// Lesson dwell passed — show a "Next" choice.
  final bool offerNext;

  /// A chat message is fresh — let the reply show instead of the guide.
  final bool chatRecent;

  /// A voice note is recording during [FirstRunGuideStep.voiceNote].
  final bool noteActive;

  /// [FirstRunGuideTiming.hatchPollMax] passed without a hatch.
  final bool hatchSlow;

  /// The server said the hatch failed (`genesis_hatch_failed`): the bubble
  /// offers "Try again" in place of the lesson.
  final bool hatchFailed;

  /// With [hatchFailed]: the drawing was refused as too like a known
  /// character, so the bubble says why and offers "Change answers" (the
  /// same answers would be refused again).
  final GenesisHatchRefusal? hatchRefusal;

  /// [FirstRunGuideStep.talkToNoa]: a few replies in — say how to end the
  /// conversation and offer "Next", even while the chat is still going.
  final bool talkEndHint;

  FirstRunGuideState copyWith({
    FirstRunGuideStep? step,
    bool? hydrated,
    bool? offerNext,
    bool? chatRecent,
    bool? noteActive,
    bool? hatchSlow,
    bool? hatchFailed,
    GenesisHatchRefusal? hatchRefusal,
    bool clearHatchRefusal = false,
    bool? talkEndHint,
  }) {
    return FirstRunGuideState(
      step: step ?? this.step,
      hydrated: hydrated ?? this.hydrated,
      offerNext: offerNext ?? this.offerNext,
      chatRecent: chatRecent ?? this.chatRecent,
      noteActive: noteActive ?? this.noteActive,
      hatchSlow: hatchSlow ?? this.hatchSlow,
      hatchFailed: hatchFailed ?? this.hatchFailed,
      hatchRefusal: clearHatchRefusal
          ? null
          : (hatchRefusal ?? this.hatchRefusal),
      talkEndHint: talkEndHint ?? this.talkEndHint,
    );
  }
}

/// Bubble copy for [step]. Null hides the guide bubble.
String? firstRunGuideMessage({
  required FirstRunGuideStep step,
  required bool phoneMode,
  required bool noteActive,
  required bool hatchSlow,
  bool hatchFailed = false,
  // With [hatchFailed]: why (the push body) — the bubble offers new answers.
  String? hatchRefusalMessage,
  bool talkEndHint = false,
  // Lessons after naming (setup outlasted the hatch): no "while we wait".
  bool afterHatch = false,
  // Connect still loading models (vision loads before voice): the talk
  // lesson says so, and typing works meanwhile.
  bool voiceReady = true,
  // Connect models still downloading / loading (Settings checklist up): the
  // talk lesson waits for them, with Open Settings to watch progress.
  bool modelsLoading = false,
}) {
  if (hatchFailed && step.waitsOnHatch) {
    if (hatchRefusalMessage != null) {
      return '$hatchRefusalMessage\n\nTap Change answers to describe it '
          'differently.';
    }
    return "Your avatar didn't finish hatching. Tap Try again and I'll start "
        "it again.";
  }
  switch (step) {
    case FirstRunGuideStep.talkToNoa:
      if (modelsLoading && !talkEndHint) {
        return "I'm still loading my AI models. Once they finish, I'll show "
            "you how to talk to me.\n\n"
            "Tap Open Settings to watch the progress.";
      }
      if (!voiceReady && !talkEndHint) {
        // Typing waits for the same session as voice, so don't offer it here.
        return "I'm still getting my voice ready — almost there. I'll let you "
            "know as soon as you can talk to me.";
      }
      if (talkEndHint) {
        return phoneMode
            ? "Nice chat! To end a conversation, stay quiet for about 10 "
                  "seconds or tap ■ below. Tap Next to keep exploring."
            : "Nice chat! To end a conversation, stay quiet for about 10 "
                  "seconds, tap ■ below, or press Halo's button. Tap Next to "
                  "keep exploring.";
      }
      if (afterHatch) {
        return phoneMode
            ? "Now say hi to me — tap 👋 below and talk, or swipe up on 👋 "
                  "to type."
            : "Now say hi to me — just say \"Hey Noa\" with Halo on, tap "
                  "👋 below, or swipe up on 👋 to type.";
      }
      return phoneMode
          ? "Your avatar is hatching! While we wait, say hi to me — tap "
                "👋 below and talk, or swipe up on 👋 to type."
          : "Your avatar is hatching! While we wait, say hi to me — just "
                "say \"Hey Noa\" with Halo on, tap 👋 below, or swipe up on "
                "👋 to type.";
    case FirstRunGuideStep.voiceNote:
      if (noteActive) {
        return phoneMode
            ? "Capturing for memory… Tell me something worth keeping, then "
                  "tap ⏹️ at the bottom left to save it."
            : "Capturing for memory… Tell me something worth keeping, then "
                  "press Halo's button again (or tap ⏹️) to save it.";
      }
      return phoneMode
          ? "I can also capture things for memory. Tap ⏺️ Memory at the bottom "
                "left, talk, then tap ⏹️ to save."
          : "I can also capture things for memory. When I'm not talking, "
                "press the button on Halo (or tap ⏺️ Memory at the bottom left), "
                "talk, then press it again to save.";
    case FirstRunGuideStep.awaitHatch:
      return hatchSlow
          ? "Your avatar is taking a little longer to hatch. I'll let you "
                "know the moment it's ready."
          : "Your avatar is almost ready — hang tight!";
    case FirstRunGuideStep.miniApps:
      return "Your avatar is ready! One more thing: tap 🛠️ at the bottom right (or "
          "swipe left) to see MiniApps — little apps you can make and share. "
          "Tap 🏠 to come back.";
    case FirstRunGuideStep.meetNpc:
      return phoneMode
          ? "You're all set! That's you on the map. Tap 👥 People to play "
                "and chat with friends, and talk to me anytime with 👋 below."
          : "You're all set! That's you on the map. Tap 👥 People to play "
                "and chat with friends, and talk to me anytime: tap 👋 below "
                "or say "
                "\"Hey Noa\".";
    case FirstRunGuideStep.none:
    case FirstRunGuideStep.done:
    case FirstRunGuideStep.meetNpcLater:
      return null;
  }
}
