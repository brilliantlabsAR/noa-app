import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/api/repositories/game_repository.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/utils/unique_id.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/genesis_entry_coordinator.dart';
import 'package:noa/features/avatar/genesis/genesis_inbox.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/genesis/pending_genesis_hatch_naming_store.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/services/voice/note_taking_active_provider.dart';
import 'package:noa/features/chat/providers/chat_bubble_visibility_gate.dart';
import 'package:noa/features/chat/providers/transcription_providers.dart';
import 'package:noa/features/chat/services/genesis_halo_display.dart';
import 'package:noa/features/notifications/providers/notification_provider.dart';
import 'package:noa/features/notifications/services/notification_inbox_ack.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_bubble_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/overlay_layer_provider.dart';
import 'package:noa/features/overlay/support/overlay_session_teardown.dart';
import 'package:noa/features/profile/providers/profile_provider.dart'
    show userIdProvider, profileProvider;
import 'package:noa/features/world/models/map_zoom_level.dart';
import 'package:noa/features/world/providers/map_local_compass_provider.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/models/records/notification_variant.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/services/game/game_fcm_payload.dart';
import 'package:noa/services/genesis/genesis_service.dart';
import 'package:noa/services/tts_audio_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'chat_overlay_provider.freezed.dart';
part 'chat_overlay_provider.g.dart';
part 'overlay/chat_overlay_agent_reply_mixin.dart';
part 'overlay/chat_overlay_cinematic_mixin.dart';
part 'overlay/chat_overlay_genesis_hatch_mixin.dart';
part 'overlay/chat_overlay_genesis_mixin.dart';
part 'overlay/chat_overlay_listening_mixin.dart';
part 'overlay/chat_overlay_messages_mixin.dart';
part 'overlay/chat_overlay_state_mixin.dart';
part 'overlay/chat_overlay_visibility_mixin.dart';

/// The different states the chat overlay can be in
enum ChatOverlayState {
  /// The overlay is completely hidden
  hidden,

  /// The overlay is collapsed to a small bubble
  collapsed,

  /// The overlay is transitioning between states
  transitioning,

  /// The overlay is expanded to fullscreen
  expanded,
}

/// Entry mode when opening the chat overlay from UI taps
enum ChatOpenMode { normal, programs }

/// Model representing the chat overlay state and data
@freezed
sealed class ChatOverlayData with _$ChatOverlayData {
  const factory ChatOverlayData({
    @Default(ChatOverlayState.hidden) ChatOverlayState state,
    @Default([]) List<ChatMessage> messages,
    @Default(0) int unreadCount,
    @Default(false) bool isTyping,
    @Default(null) String? currentSession,
    @Default(false) bool hasNewMessages,

    /// Message id used for the collapsed "index" bubble.
    @Default(null) String? indexMessageId,

    /// Message id used as the anchor when expanding.
    @Default(null) String? expandAnchorMessageId,

    // ── Genesis V3 state ──────────────────────────────────────────────────

    /// Whether Genesis questionnaire overlay is currently showing.
    @Default(false) bool showingQuestionnaire,

    /// Current backend genesis state (drives UI decisions).
    @Default(GenesisV3State.notStarted) GenesisV3State v3State,

    /// The current question step being shown to the user (1–10).
    /// 0 means not yet started.
    @Default(0) int v3CurrentStep,

    /// WHITE bubble — scenario/question prompt from server.
    @Default(null) String? v3Scenario,

    /// BLUE bubble — narrator reaction to user's previous answer.
    /// Null until the first answer is submitted.
    @Default(null) String? v3SystemResponse,

    /// Embryo stage shown (driven by v3CurrentStep after each answer).
    /// Stage 0–9 matching questions 1–10 (advances when answer is confirmed).
    @Default(0) int displayedEmbryoStage,

    /// Whether the cinematic narrative typing animation is in progress.
    @Default(false) bool isNarrativeTyping,

    /// Standalone cinematic message (XP-pending, hatch moment, errors).
    @Default(null) String? cinematicText,

    /// Whether we're waiting on a genesis check before showing normal UI.
    @Default(false) bool pendingGenesisCheck,

    /// The player's last submitted answer — shown briefly as a blue bubble
    /// before the next question sequence begins. Cleared at the start of the
    /// next [submitV3Answer] call.
    @Default(null) String? lastPlayerAnswer,

    /// VAS: Halo mic is actively doing form-fill STT for a Genesis answer.
    /// Drives home chat bar "Listening…" + locks manual send until complete.
    @Default(false) bool genesisVasFormFillActive,

    /// True when the scenario bubble finished (typing + TTS on VAS) and the user
    /// may answer via voice or the manual field. Hides home input until then.
    @Default(false) bool genesisAnswerInputReady,

    /// Set when POST …/genesis/v3/interact fails; cleared on retry / reset.
    /// UI shows a SnackBar once (see [UniversalInteractionOverlay]).
    @Default(null) String? genesisSubmitError,

    /// After [genesis_hatch_completed]: stage 9 → avatar blast, then name prompt.
    @Default(false) bool genesisHatchRevealPending,

    /// Step-10 meet copy from hatch FCM (shown after reveal).
    @Default(null) String? genesisHatchMeetPrompt,
  }) = _ChatOverlayData;
}

/// Provider that manages the global chat overlay state
@riverpod
class ChatOverlayNotifier extends _$ChatOverlayNotifier
    with
        _ChatOverlayStateMixin,
        _ChatOverlayCinematicMixin,
        _ChatOverlayVisibilityMixin,
        _ChatOverlayAgentReplyMixin,
        _ChatOverlayListeningMixin,
        _ChatOverlayMessagesMixin,
        _ChatOverlayGenesisMixin,
        _ChatOverlayGenesisHatchMixin {
  @override
  void _clearStagedHatchNameScenario() {
    _stagedGenesisHatchNameScenario = null;
  }

  /// Drop all staged hatch resume state (memory + disk) after naming succeeds.
  @override
  void _clearPendingGenesisHatchNaming({required bool clearPersisted}) {
    _stagedGenesisHatchNameScenario = null;
    _stagedGenesisHatchMeetSystemResponse = null;
    if (clearPersisted) {
      unawaited(PendingGenesisHatchNamingStore.clear());
    }
  }

  bool get isGenesisLastStoryForgeWindDownActive =>
      _genesisLastStoryForgeWindDownActive;

  /// True while name-step farewell plays after a successful name submit.
  @override
  bool get isNameFarewellPending =>
      _pendingNameCompleteUserId != null && _pendingNameCompleteParsed != null;

  bool get hasCompletedGenesisNamingThisSession => _genesisNamingSucceeded;

  static const Duration genesisNameRetryCooldown = Duration(seconds: 30);

  bool get genesisNameRetryCoolingDown {
    final at = _genesisNameLoadErrorDismissedAt;
    return at != null &&
        DateTime.now().difference(at) < genesisNameRetryCooldown;
  }

  /// Closed twice: stop auto-reopening (dead network would replay the
  /// ceremony forever). The "Tap to meet" nudge stays as the manual retry.
  bool get genesisNameAutoRetryExhausted =>
      _genesisNameLoadErrorDismissals >= 2;

  /// Hatch FCM / inbox payload is waiting until onboarding finishes (or inbox tap).
  @override
  bool get hasStagedGenesisHatch {
    final name = _stagedGenesisHatchNameScenario?.trim();
    if (name != null && name.isNotEmpty) {
      return true;
    }
    final meet = _stagedGenesisHatchMeetSystemResponse?.trim();
    if (meet != null && meet.isNotEmpty) {
      return true;
    }
    final inboxId = _pendingGenesisInboxNotificationId?.trim();
    return inboxId != null && inboxId.isNotEmpty;
  }

  bool get bubbleHasLiveMessages => _bubbleGate.hasLiveMessages;

  bool get isAgentReplyTurnFinalized => _agentReplyTurnFinalized;

  @override
  bool get hasAgentReplyPlaceholder => _agentReplyPlaceholderId != null;

  @override
  ChatOverlayData build() {
    ref.keepAlive();
    ref.listen<ConversationPhase>(conversationCoordinatorProvider, (
      previous,
      next,
    ) {
      final wasActive =
          previous != null &&
          previous != ConversationPhase.idle &&
          previous != ConversationPhase.timedOut;
      // A Noa conversation starting resets the context: note rows leave
      // the list.
      if (!wasActive &&
          next != ConversationPhase.idle &&
          next != ConversationPhase.timedOut) {
        if (hasCaptureTranscript) {
          clearForNoteTakingTransition();
        }
      }
      if (next == ConversationPhase.timedOut ||
          (next == ConversationPhase.idle && wasActive)) {
        clearInFlightAgentReplyUi();
        // A row with text stays owned by STT: a late finish may still send it
        // (timeout recovery); an abandoned turn discards it.
        cancelEmptyOnDeviceUserListening();
        return;
      }
      if (next == ConversationPhase.awaitingUserSpeech ||
          next == ConversationPhase.userSpeaking) {
        _closedUntilNextUserTurn = false;
      }
      // Drop empty Listening… when agent takes the turn; keep rows with text.
      if (next == ConversationPhase.awaitingAgent) {
        cancelEmptyOnDeviceUserListening();
      }
    });
    ref.listen(mapZoomLevelNotifierProvider, (previous, next) {
      if (next.allowsMapChrome) {
        ensureLocalCollapsedBubble();
      }
    });
    ref.listen(mapHomeChromeProvider, (previous, next) {
      if (next) {
        ensureLocalCollapsedBubble();
      }
    });
    ref.listen<bool>(mapHomeSurfaceActiveProvider, (previous, next) {
      if (next) {
        ensureLocalCollapsedBubble();
      }
    });
    // Tutorial / genesis card live in the collapsed slot: re-check the gate
    // when they change.
    ref.listen(profileProvider, (previous, next) {
      ensureLocalCollapsedBubble();
    });
    // Initial evaluation must run after build returns: the method reads
    // [state], which is uninitialized until then (fireImmediately on the
    // listeners above would throw). It re-checks every condition itself.
    //
    // The tutorial subscription is also deferred: noaTutorialProvider watches
    // this notifier (so it must go via the container, not ref.listen), and
    // initialising it synchronously here pulls in VAS → appOverlayManager →
    // activeOverlayKind, which watches this notifier while it is still
    // uninitialised ("Tried to read the state of an uninitialized provider").
    Future.microtask(() {
      if (!ref.mounted) {
        return;
      }
      final tutorialSub = ref.container.listen(noaTutorialProvider, (
        previous,
        next,
      ) {
        ensureLocalCollapsedBubble();
      });
      ref.onDispose(tutorialSub.close);
      final guideSub = ref.container.listen(firstRunGuideBubbleProvider, (
        previous,
        next,
      ) {
        if ((previous == null) != (next == null)) {
          _log.info(
            '[FIRST_RUN_BUBBLE] guide bubble '
            '${next == null ? 'cleared' : 'ready: "${next.message.length > 40 ? next.message.substring(0, 40) : next.message}"'} '
            'overlay=${state.state.name}',
          );
        }
        if (next != null) {
          ensureLocalCollapsedBubble();
        }
      });
      ref.onDispose(guideSub.close);
      // The guide bubble only re-asked to show when its own message changed:
      // after naming the overlay went hidden with the message unchanged, so
      // Home had no bubble (10-05). Re-check whenever the overlay hides.
      listenSelf((previous, next) {
        if (previous?.state == next.state || !_firstRunGuideOwnsBubble()) {
          return;
        }
        _log.info(
          '[FIRST_RUN_BUBBLE] overlay ${previous?.state.name} → '
          '${next.state.name}',
        );
        if (next.state == ChatOverlayState.hidden) {
          Future.microtask(() {
            if (ref.mounted) {
              ensureLocalCollapsedBubble();
            }
          });
        }
      });
      _restorePendingGenesisHatchNaming();
      ensureLocalCollapsedBubble();
    });
    return const ChatOverlayData();
  }

  /// Drop empty thinking placeholders when the voice session ends or times out.
  void clearInFlightAgentReplyUi() {
    setTyping(false);
    cancelAgentReplyPlaceholder();
    scrubAgentThinkingOrphans();
  }

  /// Removes every trailing thinking bubble after the latest user message.
  @override
  void scrubAgentThinkingOrphans({String? keepMessageId}) {
    _pruneOrphanAgentThinkingBubbles(keepMessageId: keepMessageId);
  }

  /// True only on the map tab (Local / Global). MiniApp never hosts the Noa bubble.
  @override
  bool _isOnMapHomeSurface() {
    try {
      final page = HeaderBrandConstants.pageValue(
        ref.read(pageControllerProvider),
      );
      return HeaderBrandConstants.mapZoneForPage(page) ==
          HeaderBrandConstants.homePageIndex;
    } catch (_) {
      return false;
    }
  }

  /// A full-screen [ActiveOverlayKind] (anything but none / program).
  /// `ref.container.read` because [activeOverlayKindProvider] watches this
  /// notifier (Riverpod 3 cycle).
  bool _fullScreenOverlayActive() {
    try {
      final kind = ref.container.read(activeOverlayKindProvider);
      return kind != ActiveOverlayKind.none &&
          kind != ActiveOverlayKind.program;
    } catch (_) {
      return false;
    }
  }

  /// Ensures the chat overlay is expanded for LiveKit turns (unless suppressed).
  ///
  /// Local map always has chrome on; Global stays Search Friends (no auto-expand).
  @override
  void ensureSurfaceForLiveKitTurn() {
    if (suppressPassiveChatUi || _autoRevealSuppressedThisSession) {
      return;
    }
    if (_closedUntilNextUserTurn) {
      _log.info(
        '[CHAT_REVEAL] skip — closed by X, waiting for next user turn '
        '(overlay=${state.state.name})',
      );
      return;
    }
    // Never open the transcript under a full-screen overlay (evolution,
    // encounter, Genesis) — it would bleed through.
    if (_fullScreenOverlayActive()) {
      return;
    }
    // Map tab only — never auto-open over MiniApp / Lab.
    if (!_isOnMapHomeSurface()) {
      return;
    }
    try {
      if (!ref.read(mapZoomLevelNotifierProvider).allowsMapChrome) {
        return;
      }
    } catch (_) {
      return;
    }
    _ensureMapChromeForChat();
    _bubbleGate.onLiveMessage();
    if (state.state == ChatOverlayState.hidden) {
      showOverlayExpanded();
    } else if (state.state == ChatOverlayState.collapsed) {
      expandOverlay();
    }
  }

  /// Non-chat flows that own the collapsed slot even with no live messages.
  /// Mirrors the tutorial / genesis-card conditions of the home stack.
  /// Evolution (separate flow) should add its own condition here.
  @override
  bool _needsNonChatBubble() {
    try {
      final tutorial = ref.container.read(noaTutorialProvider);
      if (tutorial.isActive && tutorial.currentMessage != null) {
        return true;
      }
    } catch (_) {}
    if (_firstRunGuideOwnsBubble()) {
      return true;
    }
    try {
      final profile = ref.read(profileProvider).value;
      if (profile == null) {
        return false;
      }
      final genesisState = GenesisV3State.fromString(
        profile.resolvedGenesisStateString,
      );
      return !profile.isGenesisCompleted &&
          profile.resolvedGenesisOnboardingStep < GenesisV3Steps.nameStep &&
          (genesisState == GenesisV3State.notStarted ||
              genesisState == GenesisV3State.answering);
    } catch (_) {
      return false;
    }
  }

  /// First-run guide has a message for the home bubble. Container read: the
  /// guide listens to this notifier, so `ref.read` would be circular.
  bool _firstRunGuideOwnsBubble() {
    try {
      return ref.container.read(firstRunGuideBubbleProvider) != null;
    } catch (_) {
      return false;
    }
  }

  bool get _mayShowCollapsedBubble => _bubbleGate.shouldShowCollapsedBubble(
    nonChatBubblePending: _needsNonChatBubble(),
  );

  /// Local home: chrome on and collapsed bubble visible by default.
  @override
  void ensureLocalCollapsedBubble() {
    final guideOwns = _firstRunGuideOwnsBubble();
    // Only while the first-run guide has a message: why its bubble stays off.
    void skipped(String reason) {
      if (guideOwns) {
        _log.info('[FIRST_RUN_BUBBLE] not shown — $reason');
      }
    }

    if (suppressPassiveChatUi) {
      skipped('passive chat suppressed');
      return;
    }
    if (!_isOnMapHomeSurface()) {
      skipped('not on map home surface');
      return;
    }
    try {
      if (!ref.read(mapZoomLevelNotifierProvider).allowsMapChrome) {
        skipped('zoom level hides map chrome');
        return;
      }
      // No chrome check: chrome is only off on Global, and on the way back
      // to Local this runs before setLevel re-enables it (pinch race left
      // the guide bubble hidden, 10-05). _ensureMapChromeForChat turns it on.
    } catch (_) {
      skipped('map providers unavailable');
      return;
    }
    _ensureMapChromeForChat();
    // Header X hides passive chat for the session, but the first-run guide is
    // mandatory (hatch waits on it) and must stay reachable.
    if (_autoRevealSuppressedThisSession && !guideOwns) {
      return;
    }
    // No idle greeting bubble: only live session messages / onboarding flows.
    if (!_mayShowCollapsedBubble) {
      skipped('bubble gate closed');
      return;
    }
    if (state.state == ChatOverlayState.hidden) {
      if (guideOwns) {
        _log.info('[FIRST_RUN_BUBBLE] showing overlay for guide');
      }
      showOverlay();
    }
  }

  /// Clears header-close suppress so send / expand can reveal again.
  void clearAutoRevealSuppressed() {
    _autoRevealSuppressedThisSession = false;
  }

  @override
  void _ensureMapChromeForChat() {
    try {
      ref.read(mapHomeChromeProvider.notifier).setEnabled(true);
    } catch (_) {}
  }

  @override
  void _disableMapChromeForChat() {
    try {
      if (ref.read(mapZoomLevelNotifierProvider).allowsMapChrome) {
        return;
      }
      ref.read(mapHomeChromeProvider.notifier).setEnabled(false);
    } catch (_) {}
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Genesis TTS helpers
  // ─────────────────────────────────────────────────────────────────────────

  /// True when dismissing chat UI should hard-stop TTS (Genesis workflow).
  /// Normal LiveKit chat dismiss must leave TTS playing.
  bool get shouldStopTtsOnUiDismiss =>
      state.showingQuestionnaire ||
      state.genesisHatchRevealPending ||
      (state.v3State != GenesisV3State.notStarted && !state.v3State.isComplete);

  /// Cancel any active TTS immediately and reset all TTS state.
  /// Called when the user taps the cross / closes the overlay.
  /// No-op on non-VAS platforms.
  @override
  void _cancelTts() {
    if (!VasCapability.isSupported()) {
      return;
    }

    // Only forcefully stop TTS for Genesis (and hatch reveal).
    // If the user is just dismissing a standard LiveKit chat, let the TTS
    // continue playing in the background.
    if (shouldStopTtsOnUiDismiss) {
      // Stop first — resets _isSpeaking and provider state immediately,
      // so the next turn's speak() can start cleanly.
      ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Genesis V3 state helpers
  // ─────────────────────────────────────────────────────────────────────────

  @override
  void stageGenesisStepInboxNotificationId(String? notificationId) {
    final trimmed = notificationId?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return;
    }
    _stagedGenesisStepInboxNotificationId = trimmed;
    _log.fine('Staged genesis step in_app_notification_id=$trimmed');
  }

  /// Ack consumed inbox rows, clear stale staging, stage next id from FCM, sweep orphans.
  @override
  void _finalizeGenesisInboxAfterInteract({
    required String? consumedStepId,
    required String? consumedHatchId,
    required GenesisV3InteractResponse parsed,
  }) {
    if (consumedStepId != null && consumedStepId.isNotEmpty) {
      unawaited(acknowledgeInboxById(ref, consumedStepId));
    }
    if (consumedHatchId != null &&
        consumedHatchId.isNotEmpty &&
        consumedHatchId != consumedStepId) {
      unawaited(acknowledgeInboxById(ref, consumedHatchId));
    }

    _stagedGenesisStepInboxNotificationId = nextGenesisStepInboxStagedId(
      consumedOnPost: consumedStepId,
      fromFcmResponse: parsed.inboxNotificationId,
    );

    if (consumedHatchId != null && consumedHatchId.isNotEmpty) {
      _pendingGenesisInboxNotificationId = null;
    }

    final keepId =
        _stagedGenesisStepInboxNotificationId ??
        _pendingGenesisInboxNotificationId;
    unawaited(_sweepStaleGenesisInboxRows(keepId: keepId));
  }

  @override
  Future<void> _sweepStaleGenesisInboxRows({String? keepId}) async {
    for (final notification in ref.read(notificationsListProvider).items) {
      if (notification.dismissed || notification.read) {
        continue;
      }
      if (!isGenesisRelatedInboxNotification(notification)) {
        continue;
      }
      if (keepId != null && notification.id == keepId) {
        continue;
      }
      await acknowledgeInboxNotification(ref, notification);
    }
  }

  /// Consumes the staged inbox row id for the next [genesis/interact] POST.
  @override
  int? _inboxIdForGenesisPost({required int onboardingStep}) {
    final raw = stagedInboxRawForGenesisPost(
      onboardingStep: onboardingStep,
      nameStep: GenesisV3Steps.nameStep,
      stepStagedId: _stagedGenesisStepInboxNotificationId,
      hatchPendingId: _pendingGenesisInboxNotificationId,
    );
    return GameRepository.parseInAppNotificationId(raw);
  }

  @override
  void _tryStageLatestGenesisStepInboxFromList() {
    final items = ref.read(notificationsListProvider).items;
    for (var i = items.length - 1; i >= 0; i--) {
      final n = items[i];
      if (n.dismissed || n.read) {
        continue;
      }
      if (!isGenesisStepInboxNotification(n)) {
        continue;
      }
      stageGenesisStepInboxNotificationId(n.id);
      return;
    }
  }

  @override
  void _resetGenesisState() {
    _cancelGenesisAnswerWindup();
    _stagedGenesisStepInboxNotificationId = null;
    _clearPendingGenesisHatchNaming(clearPersisted: true);
    _genesisLastStoryForgeWindDownActive = false;
    resetOverlayPromptInput(ref.container, reason: 'genesis_reset');
    // If genesis is already complete, preserve stage and v3State so the embryo
    // stays at the final embryo stage and the avatar guard (CachedAvatarBytes) still works.
    final isComplete = state.v3State.isComplete;
    state = state.copyWith(
      showingQuestionnaire: false,
      v3State: isComplete ? state.v3State : GenesisV3State.notStarted,
      v3CurrentStep: 0,
      v3Scenario: null,
      v3SystemResponse: null,
      displayedEmbryoStage: isComplete ? state.displayedEmbryoStage : 0,
      isNarrativeTyping: false,
      cinematicText: null,
      pendingGenesisCheck: false,
      lastPlayerAnswer: null,
      genesisVasFormFillActive: false,
      genesisAnswerInputReady: false,
      genesisSubmitError: null,
      genesisHatchRevealPending: false,
      genesisHatchMeetPrompt: null,
    );
  }

  @override
  void _cancelGenesisAnswerWindup() {
    _answerWindupGeneration++;
    _pendingInteractAfterAnswer = null;
    _answerSubmitStartedAt = null;
    _pendingNameCompleteUserId = null;
    _pendingNameCompleteParsed = null;
  }

  /// VAS form-fill: universal overlay sets this while Halo STT is active for Genesis.
  void setGenesisVasFormFillActive(bool active) {
    if (state.genesisVasFormFillActive == active) {
      return;
    }
    state = state.copyWith(genesisVasFormFillActive: active);
  }

  /// Universal overlay sets this when the scenario prompt is ready for an answer.
  void setGenesisAnswerInputReady(bool ready) {
    if (state.genesisAnswerInputReady == ready) {
      return;
    }
    state = state.copyWith(genesisAnswerInputReady: ready);
  }

  /// Clears the transient player-answer bubble once the next cinematic begins.
  void clearLastPlayerAnswer() {
    if (state.lastPlayerAnswer == null) {
      return;
    }
    state = state.copyWith(lastPlayerAnswer: null);
    _triggerOverlayUpdate();
  }

  void clearGenesisSubmitError() {
    if (state.genesisSubmitError == null) {
      return;
    }
    state = state.copyWith(genesisSubmitError: null);
  }

  /// After a failed `/genesis/v3/interact`, user chose **Close** on the error bubble.
  Future<void> dismissGenesisAfterInteractError() async {
    _cancelTts();
    state = state.copyWith(genesisSubmitError: null);
    await collapseOverlayAnimated();
    _resetGenesisState();
  }
}

/// Explicit rebuild tick for overlay UI refresh.
final chatOverlayStreamTickProvider = StateProvider<int>((ref) => 0);

/// Narrow watch for widgets that only render the chat message list.
///
/// Also watches a content fingerprint so streaming upserts rebuild the list
/// even if a buggy path reused the same [List] instance.
@riverpod
List<ChatMessage> chatOverlayMessages(Ref ref) {
  ref.watch(chatOverlayStreamTickProvider);
  ref.watch(
    chatOverlayNotifierProvider.select(
      (overlay) => overlay.messages
          .map(
            (m) =>
                '${m.id}:${m.content.length}:${m.content.hashCode}:'
                '${m.isTyping == true}:'
                '${m.metadata?[ChatConstants.agentReplyStreamingKey]}:'
                '${m.metadata?[ChatConstants.userTranscriptStreamingKey]}',
          )
          .join('|'),
    ),
  );
  return List<ChatMessage>.from(
    ref.watch(chatOverlayNotifierProvider).messages,
  );
}

// ── Read-side selectors (keep [ChatOverlayNotifier] as the sole writer) ─────

@riverpod
ChatOverlayState chatOverlayUiState(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select((overlay) => overlay.state),
  );
}

@riverpod
GenesisV3State chatOverlayV3State(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select((overlay) => overlay.v3State),
  );
}

@riverpod
int chatOverlayDisplayedEmbryoStage(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select(
      (overlay) => overlay.displayedEmbryoStage,
    ),
  );
}

@riverpod
bool chatOverlayShowingQuestionnaire(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select(
      (overlay) => overlay.showingQuestionnaire,
    ),
  );
}

@riverpod
bool chatOverlayPendingGenesisCheck(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select(
      (overlay) => overlay.pendingGenesisCheck,
    ),
  );
}

@riverpod
String? chatOverlayCinematicText(Ref ref) {
  return ref.watch(
    chatOverlayNotifierProvider.select((overlay) => overlay.cinematicText),
  );
}

@riverpod
bool chatOverlayIsExpanded(Ref ref) {
  final state = ref.watch(chatOverlayUiStateProvider);
  return state == ChatOverlayState.expanded ||
      state == ChatOverlayState.transitioning;
}
