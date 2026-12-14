import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/storage/app_storage.dart';
import 'package:noa/core/storage/storage_keys.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/genesis/providers/genesis_answer_edit_provider.dart';
import 'package:noa/features/bluetooth/utils/connect_modal_display_policy.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/onboarding/gates/onboarding_flow_gates.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';
import 'package:noa/features/onboarding/persistence/first_run_order_store.dart';
import 'package:noa/features/onboarding/persistence/getting_started_store.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/services/genesis/genesis_service.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';

/// Drives [FirstRunGuideStep] from live app signals. Every step either
/// completes on a real action or offers "Next" after
/// [FirstRunGuideTiming.offerNextAfter] — the user can never be stranded.
class FirstRunGuideNotifier extends Notifier<FirstRunGuideState> {
  static final _log = Logger('FirstRunGuideNotifier');

  String? _userId;
  Timer? _offerNextTimer;
  Timer? _advanceTimer;
  Timer? _chatRecentTimer;
  Timer? _hatchPollTimer;
  DateTime? _hatchPollStartedAt;

  /// Last Noa reply id when [FirstRunGuideStep.talkToNoa] began. A reply is
  /// filled into its row in place (same id, same list length), so the lesson
  /// completes on a different last-reply id, re-checked on every stream tick.
  String? _talkReplyBaselineId;
  bool _talkBaselineSet = false;

  /// Distinct Noa replies seen in [FirstRunGuideStep.talkToNoa].
  int _talkReplies = 0;
  String? _talkLastCountedId;

  /// Inbox row of the last `genesis_hatch_failed`, acked by the retry POST.
  String? _hatchFailedInboxId;

  /// Opened on a hatch-wait step: re-send the hatch once if the server is
  /// still on `ready_to_hatch` — a failure push may have landed while closed.
  bool _resendHatchOnOpen = false;
  bool _hatchRetryInFlight = false;

  /// Waits out the Home → MiniApps page animation before checking the page.
  Timer? _miniAppsSettleTimer;
  static const Duration _miniAppsSettleDelay = Duration(milliseconds: 450);
  static const double _miniAppsSettledPage = 0.95;

  @override
  FirstRunGuideState build() {
    ref.onDispose(_cancelTimers);

    ref.listen<String?>(appStateManagerProvider.select((s) => s.userId), (
      previous,
      next,
    ) {
      if (previous != next) {
        _loadForUser(next);
      }
    });
    ref.listen(profileProvider, (_, _) => _evaluate());
    ref.listen(
      noaTutorialProvider.select((t) => (t.isFullyDone, t.isActive)),
      (_, _) => _evaluate(),
    );
    ref.listen(
      chatOverlayNotifierProvider.select(
        (d) => (
          d.showingQuestionnaire,
          d.pendingGenesisCheck,
          d.cinematicText ?? '',
          d.v3State,
          d.v3CurrentStep,
        ),
      ),
      (_, _) => _evaluate(),
    );
    // New messages only: the chat clearing when a conversation ends is not
    // activity, and it hid the next lesson for the chat-recent window.
    ref.listen(chatOverlayNotifierProvider.select((d) => d.messages.length), (
      previous,
      next,
    ) {
      if (next > (previous ?? 0)) {
        _onChatActivity();
      }
    });
    ref.listen(chatOverlayStreamTickProvider, (_, _) => _onChatActivity());
    ref.listen<bool>(isNoteTakingActiveProvider, _onNoteTakingChanged);
    ref.listen<bool>(mapHomeSurfaceActiveProvider, _onHomeSurfaceChanged);
    // Voice came up mid talk lesson (models load on connect): give the user
    // the full window to actually talk before "Next".
    ref.listen<bool>(connectSessionSettledProvider, (previous, next) {
      if (next &&
          previous == false &&
          state.step == FirstRunGuideStep.talkToNoa) {
        _log.info('[FIRST_RUN] voice ready during talk lesson — Next re-armed');
        state = state.copyWith(offerNext: false);
        _armOfferNext();
      }
    });
    ref.listen<bool>(
      liveKitControllerProvider.select(
        (s) => s.sessionPhase == SessionPhase.conversing,
      ),
      _onConversingChanged,
    );
    ref.listen<bool>(encounterControllerProvider.select(_isPlayerMoveToNpc), (
      previous,
      next,
    ) {
      if (next && previous != true) {
        _onNpcTalked();
      }
    });

    // Initial state comes from storage here — writing `state` inside build()
    // would be replaced by this return value. Step side effects start after.
    final initial = _readForUser(
      ref.read(appStateManagerProvider.select((s) => s.userId)),
    );
    // A saved refusal: re-sending the same answers would be refused again.
    _resendHatchOnOpen =
        initial.step.waitsOnHatch && initial.hatchRefusal == null;
    if (initial.hydrated) {
      Future.microtask(() {
        if (!ref.mounted) {
          return;
        }
        _enterStep(state.step);
        _evaluate();
      });
    }
    return initial;
  }

  /// "Next" on a lesson the user could not (or would not) finish.
  void next() {
    if (state.hatchFailed && state.step.waitsOnHatch) {
      final refusal = state.hatchRefusal;
      if (refusal != null) {
        // The same answers would be refused again: change them first.
        unawaited(
          ref
              .read(genesisAnswerEditProvider.notifier)
              .start(
                editSteps: refusal.editSteps,
                hatchInboxId: GameRepository.parseInAppNotificationId(
                  _hatchFailedInboxId,
                ),
                onHatchStarted: _onHatchRestartedAfterEdit,
              ),
        );
        return;
      }
      unawaited(_retryHatch(reason: 'try_again'));
      return;
    }
    switch (state.step) {
      case FirstRunGuideStep.talkToNoa:
        _log.info('[FIRST_RUN] talkToNoa skipped via Next');
        _goTo(FirstRunGuideStep.voiceNote);
      case FirstRunGuideStep.voiceNote:
        _log.info('[FIRST_RUN] voiceNote skipped via Next');
        _goTo(FirstRunGuideStep.awaitHatch);
      case FirstRunGuideStep.miniApps:
        _log.info('[FIRST_RUN] miniApps skipped via Next');
        _goTo(FirstRunGuideStep.meetNpc);
      case FirstRunGuideStep.meetNpc:
        // The guide is over: there are no system NPCs to wait for any more.
        _log.info('[FIRST_RUN] tutorial-finished bubble dismissed');
        _goTo(FirstRunGuideStep.done);
      case FirstRunGuideStep.none:
      case FirstRunGuideStep.awaitHatch:
      case FirstRunGuideStep.done:
      case FirstRunGuideStep.meetNpcLater:
        return;
    }
  }

  /// The avatar has hatched: pause the lesson so the hatch + naming can take
  /// the screen; it resumes after naming (lessons are never skipped — when
  /// setup outlasts the hatch they simply come after it). A voice note being
  /// recorded finishes first (saving it ends the lessons anyway).
  void yieldToHatch({required String reason}) {
    if (!state.hydrated || !state.step.isHatchWaitLesson || state.noteActive) {
      return;
    }
    // Already named: these are the post-hatch lessons — nothing to yield to.
    if (profileGenesisNamingComplete(ref.read(profileProvider).value)) {
      return;
    }
    _log.info(
      '[FIRST_RUN] ${state.step.name} yields to hatch ($reason) — '
      'resumes after naming',
    );
    _saveResumeLesson(state.step);
    _goTo(FirstRunGuideStep.awaitHatch);
  }

  /// Lesson the hatch cut off, resumed after naming (per user).
  FirstRunGuideStep? _resumeLesson() {
    final uid = _userId;
    if (uid == null) {
      return null;
    }
    final step = FirstRunGuideStep.fromName(
      AppStorage.instance.getString(
        '${StorageKeys.firstRunGuideResumePrefix}$uid',
      ),
    );
    return step.isHatchWaitLesson ? step : null;
  }

  void _saveResumeLesson(FirstRunGuideStep? step) {
    final uid = _userId;
    if (uid == null) {
      return;
    }
    final key = '${StorageKeys.firstRunGuideResumePrefix}$uid';
    if (step == null) {
      unawaited(AppStorage.instance.delete(key));
    } else {
      unawaited(AppStorage.instance.setString(key, step.name));
    }
  }

  /// True once this user was seen unnamed on [FirstRunGuideStep.none]: the
  /// step key is written as `none` (older accounts never have the key).
  bool _guideSawUnnamed() {
    final uid = _userId;
    if (uid == null) {
      return false;
    }
    return AppStorage.instance.getString(
          '${StorageKeys.firstRunGuidePrefix}$uid',
        ) !=
        null;
  }

  void _markGuideSawUnnamed() {
    final uid = _userId;
    if (uid == null || _guideSawUnnamed()) {
      return;
    }
    unawaited(
      AppStorage.instance.setString(
        '${StorageKeys.firstRunGuidePrefix}$uid',
        FirstRunGuideStep.none.name,
      ),
    );
  }

  /// Server: the hatch did not complete (`genesis_hatch_failed`). With
  /// [refusal] (drawing refused as too like a known character) the bubble
  /// offers "Change answers" instead of "Try again".
  void onHatchFailed({
    String? inboxNotificationId,
    GenesisHatchRefusal? refusal,
  }) {
    if (!state.hydrated) {
      return;
    }
    // Named already (lessons after the hatch): a late failure is stale.
    if (profileGenesisNamingComplete(ref.read(profileProvider).value)) {
      return;
    }
    // Kept whatever the step (it may come during setup, before the hatch
    // lessons): the next hatch-wait step offers "Change answers" from it.
    if (refusal != null) {
      _storeRefusal(refusal);
    }
    if (!state.step.waitsOnHatch) {
      return;
    }
    // A reason-less copy of the same failure (its other channel) must not
    // turn "Change answers" back into a "Try again" of refused answers.
    final kept = refusal ?? state.hatchRefusal ?? _storedRefusal();
    _log.info(
      '[FIRST_RUN] hatch failed — offering '
      '${kept == null ? 'Try again' : 'Change answers'}',
    );
    _hatchFailedInboxId = inboxNotificationId ?? _hatchFailedInboxId;
    _stopHatchPoll();
    state = state.copyWith(
      hatchFailed: true,
      hatchSlow: false,
      hatchRefusal: kept,
    );
  }

  /// The answer edit sent the hatch again: back to waiting for it.
  void _onHatchRestartedAfterEdit() {
    if (!ref.mounted) {
      return;
    }
    _log.info('[FIRST_RUN] hatch re-sent after changing answers');
    _hatchFailedInboxId = null;
    _storeRefusal(null);
    state = state.copyWith(
      hatchFailed: false,
      hatchSlow: false,
      clearHatchRefusal: true,
    );
    if (state.step.waitsOnHatch) {
      _startHatchPoll();
    }
  }

  Future<void> _retryHatch({required String reason}) async {
    if (_hatchRetryInFlight) {
      return;
    }
    _hatchRetryInFlight = true;
    final userTapped = reason == 'try_again';
    _log.info('[FIRST_RUN] re-sending hatch step ($reason)');
    _storeRefusal(null);
    state = state.copyWith(
      hatchFailed: false,
      hatchSlow: false,
      clearHatchRefusal: true,
    );
    try {
      await ref
          .read(genesisServiceProvider)
          .retryHatch(
            inAppNotificationId: GameRepository.parseInAppNotificationId(
              _hatchFailedInboxId,
            ),
          );
      _hatchFailedInboxId = null;
      if (state.step.waitsOnHatch) {
        _startHatchPoll();
      }
    } catch (e) {
      _log.warning('[FIRST_RUN] hatch retry ($reason) failed: $e');
      // Only a tapped retry comes back as "Try again"; an app-open resend
      // that could not reach the server is not a failed hatch.
      if (userTapped && ref.mounted && state.step.waitsOnHatch) {
        state = state.copyWith(hatchFailed: true);
      }
    } finally {
      _hatchRetryInFlight = false;
    }
  }

  static bool _isPlayerMoveToNpc(EncounterState s) {
    if (s.status == EncounterStatus.idle || s.isPvp) {
      return false;
    }
    final isNpc =
        s.isNonCombatPve || (s.pveProfileSlug?.trim().isNotEmpty ?? false);
    return isNpc && s.combatStep == EncounterCombatStep.playerWindup;
  }

  /// Sets [_userId] and reads that user's saved step (no side effects).
  FirstRunGuideState _readForUser(String? userId) {
    _userId = (userId == null || userId.isEmpty) ? null : userId;
    final uid = _userId;
    if (uid == null) {
      return const FirstRunGuideState();
    }
    final raw = AppStorage.instance.getString(
      '${StorageKeys.firstRunGuidePrefix}$uid',
    );
    final saved = FirstRunGuideStep.fromName(raw);
    final step = saved == FirstRunGuideStep.meetNpcLater
        ? FirstRunGuideStep.done
        : saved;
    // A refused hatch survives a restart: still "Change answers", never a
    // silent re-send of the answers that were turned down.
    final refusal = step.waitsOnHatch ? _storedRefusal() : null;
    final loaded = FirstRunGuideState(
      // Saved by an older build, waiting for a first NPC talk that may never
      // come now: the guide is over.
      step: step,
      hydrated: true,
      hatchFailed: refusal != null,
      hatchRefusal: refusal,
    );
    _log.info(
      '[FIRST_RUN] loaded step=${loaded.step.name}'
      '${refusal != null ? ' (hatch refused, change answers)' : ''}',
    );
    return loaded;
  }

  String? get _refusalKey {
    final uid = _userId;
    return uid == null ? null : '${StorageKeys.firstRunGuideRefusalPrefix}$uid';
  }

  GenesisHatchRefusal? _storedRefusal() {
    final key = _refusalKey;
    return key == null
        ? null
        : GenesisHatchRefusal.fromStorage(AppStorage.instance.getString(key));
  }

  void _storeRefusal(GenesisHatchRefusal? refusal) {
    final key = _refusalKey;
    if (key == null) {
      return;
    }
    if (refusal == null) {
      unawaited(AppStorage.instance.delete(key));
    } else {
      unawaited(AppStorage.instance.setString(key, refusal.toStorage()));
    }
  }

  /// A hatch-wait step began with a refusal saved earlier (it came while the
  /// guide was elsewhere): offer "Change answers" now.
  void _applyStoredRefusal() {
    if (state.hatchRefusal != null || !state.step.waitsOnHatch) {
      return;
    }
    final refusal = _storedRefusal();
    if (refusal == null) {
      return;
    }
    if (profileGenesisNamingComplete(ref.read(profileProvider).value)) {
      _storeRefusal(null);
      return;
    }
    _stopHatchPoll();
    state = state.copyWith(hatchFailed: true, hatchRefusal: refusal);
  }

  void _loadForUser(String? userId) {
    _cancelTimers();
    _talkBaselineSet = false;
    _hatchFailedInboxId = null;
    state = _readForUser(userId);
    _resendHatchOnOpen = state.step.waitsOnHatch && state.hatchRefusal == null;
    if (!state.hydrated) {
      return;
    }
    _enterStep(state.step);
    _evaluate();
  }

  void _evaluate() {
    if (!state.hydrated || _userId == null) {
      return;
    }
    final profile = ref.read(profileProvider).value;
    if (profile == null) {
      return;
    }
    final named = profileGenesisNamingComplete(profile);
    switch (state.step) {
      case FirstRunGuideStep.none:
        if (named) {
          // Account already named before this guide existed. An account the
          // guide saw unnamed (named while setup was still running) gets the
          // lessons after setup instead.
          if (!_guideSawUnnamed()) {
            _goTo(FirstRunGuideStep.done);
            return;
          }
        } else {
          _markGuideSawUnnamed();
        }
        final tutorial = ref.read(noaTutorialProvider);
        final setupDone = profile.isUserOnboarded || tutorial.isFullyDone;
        final chat = ref.read(chatOverlayNotifierProvider);
        final cinematic = chat.cinematicText?.trim() ?? '';
        final genesisOverlayUp =
            chat.showingQuestionnaire ||
            chat.pendingGenesisCheck ||
            cinematic.isNotEmpty;
        if (setupDone &&
            !tutorial.isActive &&
            !genesisOverlayUp &&
            OnboardingFlowGates.genesisReadyForHaloAsk(profile, chat: chat)) {
          _goTo(FirstRunGuideStep.talkToNoa);
          // Setup outlasted the hatch: meet the avatar now, lessons after
          // naming (an unchanged profile would never re-run this).
          if (profileAwaitingGenesisNaming(profile)) {
            yieldToHatch(reason: 'hatched_before_lessons');
          }
        }
      case FirstRunGuideStep.talkToNoa:
      case FirstRunGuideStep.voiceNote:
        // Named already: these are the lessons after the hatch — keep them.
        if (named) {
          return;
        }
        if (profileAwaitingGenesisNaming(profile)) {
          yieldToHatch(reason: 'profile_hatched');
        }
        if (_resendHatchOnOpen) {
          _resendHatchOnOpen = false;
          if (profile.resolvedGenesisStateString == 'ready_to_hatch') {
            unawaited(_retryHatch(reason: 'app_open'));
          }
        }
      case FirstRunGuideStep.awaitHatch:
        if (named) {
          // A lesson the hatch cut off comes back now; else tutorial done.
          final resume = _resumeLesson();
          _saveResumeLesson(null);
          // Named means hatched: an earlier failure push is stale and must
          // not turn the resumed lesson's Next into "Try again".
          _hatchFailedInboxId = null;
          _storeRefusal(null);
          state = state.copyWith(hatchFailed: false, clearHatchRefusal: true);
          if (resume != null) {
            _log.info('[FIRST_RUN] named — resuming ${resume.name}');
          }
          _goTo(resume ?? _stepAfterNaming());
          return;
        }
        if (profileAwaitingGenesisNaming(profile)) {
          yieldToHatch(reason: 'profile_hatched');
        }
        if (_resendHatchOnOpen) {
          _resendHatchOnOpen = false;
          if (profile.resolvedGenesisStateString == 'ready_to_hatch') {
            unawaited(_retryHatch(reason: 'app_open'));
          }
        }
      case FirstRunGuideStep.miniApps:
      case FirstRunGuideStep.meetNpc:
      case FirstRunGuideStep.meetNpcLater:
      case FirstRunGuideStep.done:
        return;
    }
  }

  /// Short first run: MiniApps comes between naming and the map card.
  FirstRunGuideStep _stepAfterNaming() {
    return FirstRunOrderStore.isShortOrder(_userId)
        ? FirstRunGuideStep.miniApps
        : FirstRunGuideStep.meetNpc;
  }

  /// Short first run: the MiniApps step is done once MiniApps has settled on
  /// screen. Home stops being the surface mid-swipe, so check again after the
  /// page animation — a peek that springs back does not count.
  void _onHomeSurfaceChanged(bool? previous, bool next) {
    _miniAppsSettleTimer?.cancel();
    _miniAppsSettleTimer = null;
    if (next || state.step != FirstRunGuideStep.miniApps) {
      return;
    }
    _miniAppsSettleTimer = Timer(_miniAppsSettleDelay, () {
      _miniAppsSettleTimer = null;
      if (state.step != FirstRunGuideStep.miniApps) {
        return;
      }
      final controller = ref.read(pageControllerProvider);
      final page = controller.hasClients ? (controller.page ?? 0) : 0.0;
      if (page < _miniAppsSettledPage) {
        return;
      }
      _log.info('[FIRST_RUN] MiniApps reached — map card next');
      _goTo(FirstRunGuideStep.meetNpc);
    });
  }

  void _goTo(FirstRunGuideStep step) {
    if (state.step == step) {
      return;
    }
    _log.info('[FIRST_RUN] ${state.step.name} → ${step.name}');
    _cancelStepTimers();
    state = state.copyWith(
      step: step,
      offerNext: false,
      noteActive: false,
      hatchSlow: false,
      hatchFailed: step.waitsOnHatch ? state.hatchFailed : false,
      talkEndHint: false,
    );
    final uid = _userId;
    if (uid != null) {
      unawaited(
        AppStorage.instance.setString(
          '${StorageKeys.firstRunGuidePrefix}$uid',
          step.name,
        ),
      );
    }
    _enterStep(step);
    _applyStoredRefusal();
  }

  void _enterStep(FirstRunGuideStep step) {
    switch (step) {
      case FirstRunGuideStep.talkToNoa:
        _talkReplyBaselineId = _lastNoaReplyId();
        _talkBaselineSet = true;
        _talkReplies = 0;
        _talkLastCountedId = null;
        _armOfferNext();
        // The hatch runs under the lessons too: a missed push must not
        // leave the embryo up until the lesson ends.
        _startHatchPoll();
      case FirstRunGuideStep.voiceNote:
        _armOfferNext();
        _startHatchPoll();
      case FirstRunGuideStep.awaitHatch:
        _startHatchPoll();
        // Lessons after naming end here: nothing else re-evaluates (the
        // profile does not change), so move on to meetNpc now.
        Future.microtask(() {
          if (ref.mounted && state.step == FirstRunGuideStep.awaitHatch) {
            _evaluate();
          }
        });
      case FirstRunGuideStep.miniApps:
        _armOfferNext();
      case FirstRunGuideStep.none:
      case FirstRunGuideStep.meetNpc:
      case FirstRunGuideStep.meetNpcLater:
      case FirstRunGuideStep.done:
        return;
    }
  }

  void _armOfferNext() {
    _offerNextTimer?.cancel();
    _offerNextTimer = Timer(FirstRunGuideTiming.offerNextAfter, () {
      if (state.step.offersNextAfterDwell && !state.noteActive) {
        state = state.copyWith(offerNext: true);
      }
    });
  }

  String? _lastNoaReplyId() {
    final messages = ref.read(chatOverlayNotifierProvider).messages;
    for (var i = messages.length - 1; i >= 0; i--) {
      final m = messages[i];
      if (!m.isUser && !m.isImage && m.content.trim().isNotEmpty) {
        return m.id;
      }
    }
    return null;
  }

  void _onChatActivity() {
    if (!state.hydrated) {
      return;
    }
    // Let the newest message show in the home bubble for a moment.
    _chatRecentTimer?.cancel();
    if (!state.chatRecent) {
      state = state.copyWith(chatRecent: true);
    }
    _chatRecentTimer = Timer(FirstRunGuideTiming.chatRecentFor, () {
      if (state.chatRecent) {
        state = state.copyWith(chatRecent: false);
      }
    });

    if (state.step != FirstRunGuideStep.talkToNoa || !_talkBaselineSet) {
      return;
    }
    final lastReplyId = _lastNoaReplyId();
    if (lastReplyId == null ||
        lastReplyId == _talkReplyBaselineId ||
        lastReplyId == _talkLastCountedId) {
      return;
    }
    _talkLastCountedId = lastReplyId;
    _talkReplies++;
    _log.info('[FIRST_RUN] Noa reply $_talkReplies in talk lesson');
    // The checklist only appears after the map card, by which time the chat
    // has been cleared — keep the tick from the lesson itself.
    final uid = _userId;
    if (uid != null && _talkReplies == 1) {
      GettingStartedStore.saveDone(uid, {
        ...GettingStartedStore.done(uid),
        GettingStartedItem.talkToNoa,
      });
    }
    // The lesson moves on when the conversation ends; a few replies in, say
    // how to end it (the user had no way to know) and offer Next.
    if (_talkReplies < FirstRunGuideTiming.talkRepliesBeforeEndHint ||
        state.talkEndHint ||
        _advanceTimer != null) {
      return;
    }
    _advanceTimer = Timer(FirstRunGuideTiming.readReplyFor, () {
      _advanceTimer = null;
      if (state.step == FirstRunGuideStep.talkToNoa) {
        _log.info('[FIRST_RUN] talk lesson — showing how to end the chat');
        state = state.copyWith(talkEndHint: true, offerNext: true);
      }
    });
  }

  /// A Noa conversation ended (silence, ■, or Halo's button): the talk lesson
  /// is done once Noa has answered at least once.
  void _onConversingChanged(bool? previous, bool next) {
    if (previous != true || next) {
      return;
    }
    if (state.step != FirstRunGuideStep.talkToNoa || _talkReplies == 0) {
      return;
    }
    _log.info('[FIRST_RUN] conversation ended — voice note lesson next');
    // The user ended the chat and heard the reply: the next lesson shows now,
    // not after the 20 s chat-recent window (10-05 log: bubble took 17 s).
    _chatRecentTimer?.cancel();
    _chatRecentTimer = null;
    if (state.chatRecent) {
      state = state.copyWith(chatRecent: false);
    }
    _goTo(FirstRunGuideStep.voiceNote);
  }

  void _onNoteTakingChanged(bool? previous, bool next) {
    if (state.step != FirstRunGuideStep.voiceNote) {
      return;
    }
    if (next) {
      state = state.copyWith(noteActive: true, offerNext: false);
      return;
    }
    if (previous == true) {
      _log.info('[FIRST_RUN] voice note saved');
      // Same as the talk lesson: the next step shows now, not after the
      // chat-recent window (the note's own messages kept restarting it).
      _chatRecentTimer?.cancel();
      _chatRecentTimer = null;
      if (state.chatRecent) {
        state = state.copyWith(chatRecent: false);
      }
      _goTo(FirstRunGuideStep.awaitHatch);
    }
  }

  void _onNpcTalked() {
    if (!state.step.awaitsNpcTalk) {
      return;
    }
    _goTo(FirstRunGuideStep.done);
  }

  void _startHatchPoll() {
    _hatchPollTimer?.cancel();
    // Runs until named (not just hatched): a failed reload after the name
    // submit would otherwise leave the guide on "almost ready" for good.
    if (profileGenesisNamingComplete(ref.read(profileProvider).value)) {
      return;
    }
    _hatchPollStartedAt = DateTime.now();
    _hatchPollTimer = Timer.periodic(FirstRunGuideTiming.hatchPollEvery, (_) {
      final startedAt = _hatchPollStartedAt;
      if (startedAt != null &&
          DateTime.now().difference(startedAt) >=
              FirstRunGuideTiming.hatchPollMax) {
        _log.info(
          '[FIRST_RUN] hatch still pending after poll window — '
          'checking every ${FirstRunGuideTiming.hatchPollSlowEvery.inMinutes} min',
        );
        _hatchPollTimer?.cancel();
        _hatchPollStartedAt = null;
        if (state.step == FirstRunGuideStep.awaitHatch) {
          state = state.copyWith(hatchSlow: true);
        }
        _hatchPollTimer = Timer.periodic(
          FirstRunGuideTiming.hatchPollSlowEvery,
          (_) => _reloadProfileForHatch(),
        );
        return;
      }
      _reloadProfileForHatch();
    });
  }

  void _reloadProfileForHatch() {
    unawaited(
      ref.read(profileProvider.notifier).reload().then<void>((_) {}).catchError(
        (Object e) {
          _log.fine('[FIRST_RUN] hatch poll reload failed: $e');
        },
      ),
    );
  }

  void _stopHatchPoll() {
    _hatchPollTimer?.cancel();
    _hatchPollTimer = null;
    _hatchPollStartedAt = null;
  }

  /// Timers owned by the current step.
  void _cancelStepTimers() {
    _offerNextTimer?.cancel();
    _offerNextTimer = null;
    _miniAppsSettleTimer?.cancel();
    _miniAppsSettleTimer = null;
    _advanceTimer?.cancel();
    _advanceTimer = null;
    _stopHatchPoll();
  }

  void _cancelTimers() {
    _cancelStepTimers();
    _chatRecentTimer?.cancel();
    _chatRecentTimer = null;
  }
}

final firstRunGuideProvider =
    NotifierProvider<FirstRunGuideNotifier, FirstRunGuideState>(
      FirstRunGuideNotifier.new,
    );
