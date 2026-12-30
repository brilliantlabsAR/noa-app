part of 'package:noa/features/chat/providers/chat_overlay_provider.dart';

/// Minimum time the blue player-answer bubble stays visible before the next
/// narrator line / question sequence (matches combat [playerWindup]).
const _playerAnswerWindup = Duration(seconds: 2);

final _log = Logger('ChatOverlayNotifier');

// ─────────────────────────────────────────────────────────────────────────
// Chat messages
// ─────────────────────────────────────────────────────────────────────────

// Maximum number of messages retained in memory. Oldest are trimmed when
// exceeded — they are off-screen and unreachable by the user anyway.
const int _maxMessages = 200;

/// Fields shared by [ChatOverlayNotifier] and its part mixins.
mixin _ChatOverlayStateMixin on _$ChatOverlayNotifier {
  Completer<void>? _collapseCompleter;

  bool _genesisDismissInProgress = false;

  String? _pendingGenesisInboxNotificationId;

  String? _stagedGenesisStepInboxNotificationId;

  /// Staged hatch name copy — cleared once linked to [ChatOverlayData.v3Scenario].
  String? _stagedGenesisHatchNameScenario;

  /// Staged meet narrator line (survives cold start via [PendingGenesisHatchNamingStore]).
  String? _stagedGenesisHatchMeetSystemResponse;

  /// After last story [genesis_ready_to_hatch]: show blue [v3SystemResponse], then forge copy.
  bool _genesisLastStoryForgeWindDownActive = false;

  /// Successful name interact this session — block hatch ceremony re-entry.
  bool _genesisNamingSucceeded = false;

  /// Closed after the name prompt failed to load — naming auto-reopens only
  /// after [genesisNameRetryCooldown] so a dead network cannot loop the popup.
  DateTime? _genesisNameLoadErrorDismissedAt;

  int _genesisNameLoadErrorDismissals = 0;

  /// Staged interact result — applied after the player-answer windup (PvE-style).
  GenesisV3InteractResponse? _pendingInteractAfterAnswer;

  DateTime? _answerSubmitStartedAt;

  int _answerWindupGeneration = 0;

  /// Sync guard — blocks double-tap before pendingGenesisCheck propagates.
  bool _genesisAnswerSubmitInFlight = false;

  /// Name-step: defer [_completeGenesisNaming] until farewell bubble plays.
  String? _pendingNameCompleteUserId;

  GenesisV3InteractResponse? _pendingNameCompleteParsed;

  /// LiveKit tool RPCs (vibe_code / run_mini_app) — suppress overlay UI for the
  /// duration of the RPC only.
  int _backgroundToolSessionDepth = 0;

  /// VibeCode miniapp build lifecycle — stays active from [beginMiniappBuildSuppression]
  /// until the job reaches a terminal FCM status (or the RPC fails).
  int _miniappBuildSuppressionDepth = 0;

  Timer? _miniappSuppressionSafetyTimer;

  /// After header close (X), skip LiveKit / send auto-expand until swipe reveal.
  bool _autoRevealSuppressedThisSession = false;

  /// Local header X: late turns of the closed conversation (goodbye text,
  /// TTS-fail fallback) must not re-expand it. Cleared by the next user turn
  /// or a user reopen.
  bool _closedUntilNextUserTurn = false;

  /// Idle-bubble gate: no collapsed bubble until this session has messages.
  final ChatBubbleVisibilityGate _bubbleGate = ChatBubbleVisibilityGate();

  /// Placeholder bubble shown while the cloud agent is thinking (VAS voice turns).
  String? _agentReplyPlaceholderId;

  /// Pending voice-unavailable hint for next agent upsert (TTS failed pre-text).
  bool _pendingAgentVoiceUnavailableHint = false;

  /// fullOnDevice Listening… placeholder message id.
  String? _onDeviceListeningMessageId;

  /// Capture clip live id → the newest chat row for that clip.
  final Map<String, String> _captureLiveMessageIds = {};

  /// Clips whose live row already became a committed speaker turn.
  final Set<String> _captureLiveCommitted = {};

  /// Set when [replaceAgentReplyPlaceholder] finalizes the current turn reply.
  bool _agentReplyTurnFinalized = false;

  /// Active voice-reply message eligible for cinematic reveal (last turn only).
  String? _liveCinematicMessageId;

  /// Typewriter progress for [_liveCinematicMessageId] — survives list rebuilds.
  int _liveCinematicRevealedChars = 0;

  /// Locked when the first streamed chunk arrives: overlay was expanded then.
  bool _liveCinematicEligible = false;

  /// True from first cinematic chunk until [settleLiveCinematicReply].
  bool _liveCinematicSessionActive = false;

  // Implemented in this class or its other part mixins.
  void _clearStagedHatchNameScenario();
  void _clearPendingGenesisHatchNaming({required bool clearPersisted});
  bool get isNameFarewellPending;
  bool get hasStagedGenesisHatch;
  bool get hasAgentReplyPlaceholder;
  void _bumpChatOverlayStreamTick();
  bool get isChatListExpanded;
  bool isLiveCinematicMessage(String messageId);
  ChatMessage? _messageById(String messageId);
  void settleLiveCinematicReply();
  void _beginLiveCinematicSession(String messageId);
  void syncLiveCinematicEligibilityOnExpand();
  bool get suppressPassiveChatUi;
  void scrubAgentThinkingOrphans({String? keepMessageId});
  bool _isOnMapHomeSurface();
  void ensureSurfaceForLiveKitTurn();
  bool _needsNonChatBubble();
  void ensureLocalCollapsedBubble();
  void _ensureMapChromeForChat();
  void _disableMapChromeForChat();
  void _cancelTts();
  void stageGenesisStepInboxNotificationId(String? notificationId);
  void _finalizeGenesisInboxAfterInteract({
    required String? consumedStepId,
    required String? consumedHatchId,
    required GenesisV3InteractResponse parsed,
  });
  Future<void> _sweepStaleGenesisInboxRows({String? keepId});
  int? _inboxIdForGenesisPost({required int onboardingStep});
  void _tryStageLatestGenesisStepInboxFromList();
  void _resetGenesisState();
  void _cancelGenesisAnswerWindup();
  void showOverlayExpanded({bool userInitiated = false});
  void resetVisibility();
  void _triggerOverlayUpdate();
  void expandOverlay({bool userInitiated = true});
  void collapseOverlay();
  Future<void> collapseOverlayAnimated();
  int _indexOfLastUserMessage();
  String? _inFlightAgentReplyAfterLastUser();
  void onUserTurnStarted();
  bool _isInFlightAgentReplyMessage(ChatMessage message);
  void cancelAgentReplyPlaceholder();
  void addMessage(ChatMessage message, {bool suppressNotification = false});
  void setTyping(bool isTyping);
  void removeMessage(String id);
  void markMessagesAsRead();
  Future<bool> _tryBeginGenesisHatchNamingFromInApp();
  Future<bool> startQueuedGenesisHatchIfReady();
  void _restorePendingGenesisHatchNaming();
  Future<void> dismissGenesisNameLoadError();
  Future<void> _showAvatarGeneratingMessageAndClose({String? systemResponse});
  Future<void> _finishAfterHatch(String userId);
}
