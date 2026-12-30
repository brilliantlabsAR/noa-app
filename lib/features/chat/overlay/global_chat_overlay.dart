import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/features/world/providers/map_zoom_level_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/core/constants/app_constants.dart';
import 'package:noa/core/constants/chat_constants.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/core/theme/chat_bubble_theme.dart';
import 'package:noa/features/avatar/constants/growth_hud_layout_constants.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/models/chat_message.dart';
import 'package:noa/features/chat/overlay/transcript_list_layout.dart';
import 'package:noa/features/chat/overlay/widgets/cinematic_text_view.dart';
import 'package:noa/features/chat/overlay/widgets/expanded_chat_view.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/providers/mini_app_run_chip_provider.dart';
import 'package:noa/features/chat/services/genesis_halo_display.dart';
import 'package:noa/features/chat/widgets/agent_cinematic_reply_bubble.dart';
import 'package:noa/features/chat/widgets/agent_thinking_bubble.dart';
import 'package:noa/features/chat/widgets/chat_image_message_row.dart';
import 'package:noa/providers/agent_tool_activity_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/conversation_coordinator.dart';
import 'package:noa/features/chat/widgets/floating_chat_bubble.dart';
import 'package:noa/features/chat/widgets/agent_voice_unavailable_hint.dart';
import 'package:noa/features/chat/widgets/mini_app_run_chip.dart';
import 'package:noa/features/chat/widgets/capture_speaker_label.dart';
import 'package:noa/features/chat/widgets/user_listening_bubble.dart';
import 'package:noa/features/chat/widgets/user_send_status_hint.dart';
import 'package:noa/features/chat/widgets/user_transcribing_hint.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/home/widgets/home_notification_stack.dart';
import 'package:noa/features/navigation/providers/page_bounds_provider.dart';
import 'package:noa/features/notifications/providers/notifications_session_host.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/widgets/global/header_system.dart';
import 'package:noa/widgets/line_reveal_text.dart';

// Intentionally no logger here — this overlay runs on every screen and we
// don't want to spam logs unless we hit a real failure path.

/// A simplified global chat overlay that provides floating chat functionality
/// accessible from anywhere in the app. This widget is rendered by the
/// OverlayPortal in navigation_shell and watches ChatOverlayProvider for state.
class GlobalChatOverlay extends ConsumerStatefulWidget {
  const GlobalChatOverlay({super.key});

  @override
  ConsumerState<GlobalChatOverlay> createState() => _GlobalChatOverlayState();
}

class _GlobalChatOverlayState extends ConsumerState<GlobalChatOverlay>
    with TickerProviderStateMixin {
  late AnimationController _transitionController;
  late Animation<double> _morphAnimation;
  bool _scrolledToFocusedOnExpand = false;
  PageController? _pageController;
  double _pagePosition = HeaderBrandConstants.homePageIndex.toDouble();

  final ScrollController _scrollController = ScrollController();
  final GlobalKey _expandedTranscriptListKey = GlobalKey();
  double _previousKeyboardHeight = 0.0;
  int _lastActiveChatMessageCount = 0;
  String? _lastChatFingerprint;

  // ── Cinematic text state (still used for XP/hatch cinematic messages) ───────
  bool? _lastShowingQuestionnaire;
  String? _lastCinematicText;

  /// Full cinematic text (plus waiting dots); [_cinematicTypingIndex] paces
  /// how much of it [LineRevealText] has faded in.
  String _cinematicTypingText = '';
  int _cinematicTypingIndex = 0;
  bool _cinematicTypingDone = false;
  double _cinematicOpacity = 0.0;

  void _resetCinematicState() {
    _lastCinematicText = null;
    _cinematicTypingText = '';
    _cinematicTypingIndex = 0;
    _cinematicTypingDone = false;
    _cinematicOpacity = 0.0;
  }

  /// Start typing animation for a standalone cinematic message
  void _startCinematicTextTyping(String text) async {
    final notifier = ref.read(chatOverlayNotifierProvider.notifier);
    notifier.setNarrativeTyping(true);

    setState(() {
      _cinematicTypingText = text;
      _cinematicTypingIndex = 0;
      _cinematicTypingDone = false;
      _cinematicOpacity = 0.0;
    });

    if (!await _delay(100)) {
      return _endNarrativeTyping(notifier);
    }

    setState(() => _cinematicOpacity = 1.0);

    if (!await _delay(300)) {
      return _endNarrativeTyping(notifier);
    }

    // Type text character by character (Unicode-safe via grapheme clusters)
    // Speed: 1 char / 80 ms ≈ 12 chars/sec — calibrated to the speech rate
    // of NeuTTS (the earlier voice).
    final characters = text.characters.toList();
    const charsPerTick = 1;

    while (_cinematicTypingIndex < characters.length) {
      if (!mounted) {
        return _endNarrativeTyping(notifier);
      }

      final endIndex = (_cinematicTypingIndex + charsPerTick).clamp(
        0,
        characters.length,
      );
      setState(() => _cinematicTypingIndex = endIndex);

      if (!await _delay(80)) {
        return _endNarrativeTyping(notifier);
      }
    }

    _endNarrativeTyping(notifier);
    setState(() => _cinematicTypingDone = true);

    if (!text.startsWith('Hold on')) {
      return;
    }

    // Animate trailing dots to signal activity on waiting messages
    const dotPatterns = ['.', '..', '...'];
    var dotIndex = 0;

    while (mounted) {
      if (ref.read(chatOverlayCinematicTextProvider) != text) {
        break;
      }

      if (!await _delay(500)) {
        break;
      }

      setState(() {
        _cinematicTypingText = '$text${dotPatterns[dotIndex]}';
        _cinematicTypingIndex = _cinematicTypingText.characters.length;
      });
      dotIndex = (dotIndex + 1) % dotPatterns.length;
    }
  }

  /// Returns true if still mounted after [ms], false otherwise.
  Future<bool> _delay(int ms) async {
    await Future.delayed(Duration(milliseconds: ms));
    return mounted;
  }

  void _endNarrativeTyping(ChatOverlayNotifier notifier) {
    notifier.setNarrativeTyping(false);
  }

  @override
  void initState() {
    super.initState();

    // Initialize transition animations (600ms total for smooth morphing)
    _transitionController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );

    // Morph animation: Controls the content fade-in during expansion
    _morphAnimation = CurvedAnimation(
      parent: _transitionController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeInOut),
    );
    _transitionController.addStatusListener(_onTransitionStatus);

    // Track page position so we can parallax the collapsed bubble with swipes.
    // Guard hasClients: reading .page before PageView attaches throws
    // StateError ("Bad state: No element") in release.
    _pageController = ref.read(pageControllerProvider);
    final pageController = _pageController;
    _pagePosition = (pageController != null && pageController.hasClients)
        ? (pageController.page ?? pageController.initialPage.toDouble())
        : (pageController?.initialPage.toDouble() ??
              HeaderBrandConstants.homePageIndex.toDouble());
    _pageController?.addListener(_onPageScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      ref
          .read(chatOverlayNotifierProvider.notifier)
          .ensureLocalCollapsedBubble();
    });
  }

  @override
  void dispose() {
    _transitionController.removeStatusListener(_onTransitionStatus);
    _transitionController.dispose();
    _scrollController.dispose();
    _pageController?.removeListener(_onPageScroll);
    super.dispose();
  }

  void _onPageScroll() {
    final controller = _pageController;
    if (controller == null || !controller.hasClients) {
      return;
    }
    final p = controller.page;
    if (p == null) {
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _pagePosition = p;
    });
  }

  void _onTransitionStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) {
      return;
    }
    final uiState = ref.read(chatOverlayUiStateProvider);
    if (uiState == ChatOverlayState.expanded) {
      // Swap off AnimatedBuilder/Opacity once the open animation finishes.
      setState(() {});
    }
  }

  // Input + sending is handled by the persistent bottom rail owned by
  // NavigationShell. The overlay focuses on rendering + layout only.

  bool get _isTranscriptCollapsing {
    return _transitionController.status == AnimationStatus.reverse;
  }

  bool _isSettledExpandedTranscript() {
    return ref.read(chatOverlayUiStateProvider) == ChatOverlayState.expanded &&
        _transitionController.status == AnimationStatus.completed;
  }

  /// Latest messages sit at scroll offset 0 because the transcript ListView
  /// is reverse. Oldest messages are at [maxScrollExtent].
  void _scrollToBottom({bool animated = true}) {
    if (_isTranscriptCollapsing) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      if (_isTranscriptCollapsing) {
        return;
      }
      final target = _scrollController.position.minScrollExtent;
      if (animated) {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
        return;
      }
      _scrollController.jumpTo(target);
    });
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notificationsSessionHostProvider);
    ref.watch(chatOverlayStreamTickProvider);
    // Overlay [state] alone does not change during lk.transcription streaming;
    // without watching message content the expanded list never repaints.
    ref.watch(chatOverlayMessagesProvider);

    ref.listen(chatOverlayMessagesProvider, (previous, next) {
      if (previous == null) {
        return;
      }
      final previousFingerprint = previous
          .map((m) => '${m.id}:${m.content.length}')
          .join('|');
      final nextFingerprint = next
          .map((m) => '${m.id}:${m.content.length}')
          .join('|');
      if (previousFingerprint != nextFingerprint) {
        // lk.transcription upserts can leave the expanded layer visually stuck
        // (Opacity/AnimatedBuilder cache) even though Riverpod state is fresh.
        // Hot reload fixes it — explicit setState forces a full repaint.
        if (mounted) {
          setState(() {});
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _scrollToBottom(animated: _isSettledExpandedTranscript());
          }
        });
      }
    });

    final encounterActive = ref.watch(
      encounterControllerProvider.select(
        (s) => s.status != EncounterStatus.idle,
      ),
    );

    final overlayUiState = ref.watch(chatOverlayUiStateProvider);
    final showingGenesis = ref.watch(chatOverlayShowingQuestionnaireProvider);

    // Start slide-in animation when expanded
    if (overlayUiState == ChatOverlayState.expanded &&
        (_transitionController.status == AnimationStatus.dismissed ||
            _transitionController.status == AnimationStatus.reverse)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            ref.read(chatOverlayUiStateProvider) == ChatOverlayState.expanded) {
          _transitionController.forward();
        }
      });
    }

    // Listen to overlay state changes and update animations
    ref.listen<ChatOverlayData>(chatOverlayNotifierProvider, (previous, next) {
      if (previous?.state != next.state) {
        switch (next.state) {
          case ChatOverlayState.expanded:
            if (_transitionController.status != AnimationStatus.forward &&
                _transitionController.status != AnimationStatus.completed) {
              _transitionController.forward();
            }
            if (!_scrolledToFocusedOnExpand) {
              // Reverse ListView already paints the latest messages at offset
              // 0. Jump immediately so we never wait out the open animation
              // on a top-of-list first frame.
              if (next.messages.isNotEmpty) {
                _scrollToBottom(animated: false);
              }
              _scrolledToFocusedOnExpand = true;
            }
            break;
          case ChatOverlayState.collapsed:
            if (_transitionController.status != AnimationStatus.reverse &&
                _transitionController.status != AnimationStatus.dismissed) {
              _transitionController.reverse();
            }
            // When the reverse animation finishes (dismissed), signal the
            // provider so any awaiting callers can proceed (e.g., tab nav).
            void onStatus(AnimationStatus status) {
              if (status == AnimationStatus.dismissed) {
                _transitionController.removeStatusListener(onStatus);
                ref
                    .read(chatOverlayNotifierProvider.notifier)
                    .notifyCollapseAnimationComplete();
              }
            }
            _transitionController.addStatusListener(onStatus);
            _scrolledToFocusedOnExpand = false;
            break;
          case ChatOverlayState.hidden:
            _transitionController.reset();
            _scrolledToFocusedOnExpand = false;
            break;
          case ChatOverlayState.transitioning:
            // Animation state handled above
            break;
        }
      }
    });

    // Send embryo stage to glasses when Genesis opens or stage advances
    ref.listen<ChatOverlayData>(chatOverlayNotifierProvider, (previous, next) {
      // Fire when questionnaire first opens → show embryo on glasses
      final justOpened =
          previous?.showingQuestionnaire == false &&
          next.showingQuestionnaire == true;
      if (justOpened) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(
              sendGenesisEmbryoStageToHalo(
                ref.read(displayControllerProvider.notifier),
                next.displayedEmbryoStage,
              ),
            );
          }
        });
        return;
      }

      // Fire when user closes Genesis (cross pressed).
      // Display cleanup is handled by the LK controller's
      // resumeNoaPipelineAfterOverlay (VoiceSessionBehavior.onOverlayExit),
      // which restores capturing (hybrid/full),
      // switching Lua away from imageLayout and tearing down the embryo image
      // render pass. No explicit clearImageDisplay needed here — Lua ignores
      // CLEAR_ISB_MSG outside imageLayout so the layout switch clears the
      // sprite.
      final justClosed =
          previous?.showingQuestionnaire == true &&
          next.showingQuestionnaire == false;
      if (justClosed) {
        return;
      }

      // Fire when stage advances (questionnaire or hatch-reveal naming).
      final genesisOnHalo =
          next.showingQuestionnaire || next.genesisHatchRevealPending;
      if (genesisOnHalo &&
          previous?.displayedEmbryoStage != next.displayedEmbryoStage) {
        final hatchingPhase = ref.read(hatchingStateProvider);
        if (hatchingPhase == HatchingPhase.blasting ||
            hatchingPhase == HatchingPhase.revealingAvatar) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            unawaited(
              sendGenesisEmbryoStageToHalo(
                ref.read(displayControllerProvider.notifier),
                next.displayedEmbryoStage,
              ),
            );
          }
        });
      }
    });

    // When hatch blast starts, show the hatched avatar on Halo (not embryo).
    ref.listen<HatchingPhase>(hatchingStateProvider, (previous, next) {
      if (next != HatchingPhase.blasting ||
          previous == HatchingPhase.blasting) {
        return;
      }
      final genesis = ref.read(chatOverlayNotifierProvider);
      if (!genesis.showingQuestionnaire && !genesis.genesisHatchRevealPending) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        unawaited(pushGenesisHatchAvatarToHalo(ref));
      });
    });

    // Full-screen encounter mode, Genesis questionnaire, challenge wizard, or
    // any other full-screen overlay (evolution): hide the
    // notification/chat overlay UI entirely so nothing bleeds through.
    // A running mini-app (program) is not full-screen — keep the overlay.
    final wizardActive = ref.watch(
      challengeWizardProvider.select((s) => s.isActive),
    );
    final overlayKind = ref.watch(activeOverlayKindProvider);
    final fullScreenOverlayActive =
        overlayKind != ActiveOverlayKind.none &&
        overlayKind != ActiveOverlayKind.program;
    if (encounterActive ||
        showingGenesis ||
        wizardActive ||
        fullScreenOverlayActive) {
      return const SizedBox.shrink();
    }

    return _buildOverlayContent();
  }

  Widget _buildOverlayContent() {
    final uiState = ref.watch(chatOverlayUiStateProvider);
    // Prefer the measured header bounds when available so clipping and
    // anchoring stay locked to the actual NOA logo position.
    final bounds = ref.watch(pageBoundsProvider);
    final headerHeight =
        bounds.headerRect?.bottom ??
        HeaderSystem.calculateTotalHeaderHeight(context);

    final isFullyExpanded =
        uiState == ChatOverlayState.expanded &&
        _transitionController.status == AnimationStatus.completed;

    // Bubble / expanded sheet is map-only (Local + Global). Never paint over MiniApp.
    final onMapHome =
        HeaderBrandConstants.mapZoneForPage(_pagePosition) ==
        HeaderBrandConstants.homePageIndex;
    if (!onMapHome) {
      return const SizedBox.shrink();
    }

    // Expanded chat must NOT sit inside AnimatedBuilder/Opacity once the open
    // animation finishes — those layers can cache the first stream frame.
    if (isFullyExpanded) {
      return _buildExpandedOverlayLayer(
        headerHeight,
        fadeOpacity: 1.0,
        wrapOpacity: false,
      );
    }

    return AnimatedBuilder(
      animation: _transitionController,
      builder: (context, child) {
        // Determine what to show based on state
        final isExpanded =
            uiState == ChatOverlayState.expanded ||
            uiState == ChatOverlayState.transitioning;
        final isCollapsed = uiState == ChatOverlayState.collapsed;

        if (!isExpanded && !isCollapsed) {
          return const SizedBox.shrink();
        }

        // Show notification stack when collapsed; position and opacity
        // are driven by PageView position so it slides/fades with swipes.
        if (isCollapsed && _transitionController.value == 0.0) {
          // Chrome off = bubble not present (do not Opacity-0 — that still
          // hit-tests and steals map / avatar taps).
          final chromeOn = ref.watch(mapHomeChromeProvider);
          // Never show the tutorial/notification bubble over Settings —
          // scan coach owns that step; bubble + sheet fight for space.
          final settingsOpen = ref.watch(settingsOverlayOpenProvider);
          if (!chromeOn || settingsOpen) {
            final stackExpanded = ref.read(notificationStackExpandedProvider);
            if (stackExpanded) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) {
                  return;
                }
                ref.read(notificationStackExpandedProvider.notifier).collapse();
              });
            }
            return const SizedBox.shrink();
          }

          final anchorTop = headerHeight;

          // Parallax opposite swipe relative to Home page (index 0).
          final screenWidth = MediaQuery.of(context).size.width;
          final deltaFromHome =
              _pagePosition - HeaderBrandConstants.homePageIndex;
          final dx = -deltaFromHome * screenWidth;
          final opacity = (1.0 - deltaFromHome.abs()).clamp(0.0, 1.0);
          // Off-home tab fade: also drop hit-testing while nearly invisible.
          if (opacity < 0.05) {
            return const SizedBox.shrink();
          }

          return Positioned.fill(
            child: Stack(
              children: [
                Positioned(
                  top: anchorTop,
                  left: 16,
                  right: 16,
                  child: IgnorePointer(
                    ignoring: opacity < 0.99,
                    child: Opacity(
                      opacity: opacity,
                      child: Transform.translate(
                        offset: Offset(dx, 0),
                        child: KeyedSubtree(
                          key: ref.read(coachMarkKeysProvider).bubbleKey,
                          child: const HomeNotificationStack(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final fadeOpacity = _transitionController.value.clamp(0.0, 1.0);
        final shortTranscript = ref.read(
          chatOverlayMessagesProvider.select((m) => m.length <= 2),
        );
        return _buildExpandedOverlayLayer(
          headerHeight,
          fadeOpacity: fadeOpacity,
          wrapOpacity: fadeOpacity < 1.0 && !shortTranscript,
        );
      },
    );
  }

  /// Expanded transcript: full bleed. It runs to the top of the screen and
  /// passes behind the NOA header (which paints above it) exactly as it
  /// already passes behind the talk bar at the bottom. The list's reverse
  /// padding keeps the newest row resting clear of the header; only what is
  /// scrolled past goes behind it.
  Widget _buildExpandedOverlayLayer(
    double headerHeight, {
    required double fadeOpacity,
    required bool wrapOpacity,
  }) {
    return Builder(
      builder: (context) {
        final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;

        // The transcript is full bleed, but it lives in the root OverlayPortal
        // — above the shell, so above the NOA header too. It cannot pass
        // *under* the logo; instead it fades out across the header band, so a
        // white bubble never collides with the white logo.
        Widget chatLayer = ShaderMask(
          shaderCallback: (bounds) {
            final fadeEnd = bounds.height <= 0
                ? 0.0
                : (headerHeight / bounds.height).clamp(0.0, 1.0);
            return LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Color(0x00000000), Color(0xFF000000)],
              stops: [fadeEnd * 0.45, fadeEnd],
            ).createShader(bounds);
          },
          blendMode: BlendMode.dstIn,
          child: _buildExpandedChatContent(),
        );
        if (wrapOpacity) {
          chatLayer = Opacity(opacity: fadeOpacity, child: chatLayer);
        }

        return Positioned.fill(
          child: Stack(
            children: [
              // Leave the header band alone. This layer is in the root
              // OverlayPortal, above the shell, so a full-bleed catcher here
              // swallows taps meant for the NOA logo and the close button.
              Positioned(
                top: headerHeight,
                left: 0,
                right: 0,
                bottom: 0,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragEnd: (details) {
                    if (details.primaryVelocity != null &&
                        details.primaryVelocity! < -200) {
                      ref
                          .read(chatOverlayNotifierProvider.notifier)
                          .collapseOverlayAnimated();
                    }
                  },
                ),
              ),
              Positioned(
                top: 0,
                left: 8,
                right: 8,
                bottom: keyboardHeight,
                child: chatLayer,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildExpandedChatContent() {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    final showingQuestionnaire = ref.watch(
      chatOverlayShowingQuestionnaireProvider,
    );
    final cinematicText = ref.watch(chatOverlayCinematicTextProvider);

    // Auto-scroll when keyboard appears
    // For Genesis questionnaire: scroll to TOP (content is at top)
    // For regular chat: scroll to BOTTOM (newest messages at bottom)
    if (keyboardHeight > 0 && _previousKeyboardHeight == 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (showingQuestionnaire || cinematicText != null) {
          _scrollToTop();
        } else {
          _scrollToBottom();
        }
      });
    }
    _previousKeyboardHeight = keyboardHeight;

    return ExpandedChatView(
      child: Stack(
        children: [
          Positioned.fill(child: _buildMessagesList(keyboardHeight)),
          // A mini app Noa started from this chat: say so, with a way to it.
          // Just above the dock, in room the list leaves for it.
          Positioned(
            bottom: _dockClearance(),
            left: 16,
            right: 16,
            child: const MiniAppRunChip(),
          ),
        ],
      ),
    );
  }

  /// Space the dock and input bar take at the bottom of the chat.
  double _dockClearance() =>
      MediaQuery.paddingOf(context).bottom +
      GrowthHudLayoutConstants.chatInputBottomMargin +
      GrowthHudLayoutConstants.chatInputBarHeight +
      // Clears the small "type" line on the Home dock's 👋 as well.
      28;

  Widget _buildMessagesList(double keyboardHeight) {
    // Ensure the message list subtree rebuilds on every streaming upsert.
    ref.watch(chatOverlayMessagesProvider);

    final bounds = ref.watch(pageBoundsProvider);
    final headerHeight =
        bounds.headerRect?.bottom ??
        HeaderSystem.calculateTotalHeaderHeight(context);

    // ── Questionnaire state change → reset cinematic state synchronously ──
    final isShowingQuestionnaire = ref.watch(
      chatOverlayShowingQuestionnaireProvider,
    );
    if (_lastShowingQuestionnaire == true && !isShowingQuestionnaire) {
      _resetCinematicState();
    }
    _lastShowingQuestionnaire = isShowingQuestionnaire;

    // ── Cinematic text changes → kick off typing animation ─────────────────
    final cinematicText = ref.watch(chatOverlayCinematicTextProvider);
    if (cinematicText != null && cinematicText != _lastCinematicText) {
      _lastCinematicText = cinematicText;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startCinematicTextTyping(cinematicText);
      });
    } else if (cinematicText == null && _lastCinematicText != null) {
      _lastCinematicText = null;
      _cinematicTypingText = '';
      _cinematicTypingIndex = 0;
      _cinematicTypingDone = false;
      _cinematicOpacity = 0.0;
    }

    // ── Routing ────────────────────────────────────────────────────────────
    // Standalone cinematic text (XP pending / hatch moment)
    if (cinematicText != null) {
      return _buildCinematicTextDisplay(headerHeight, keyboardHeight);
    }

    final v3State = ref.watch(chatOverlayV3StateProvider);
    final pendingGenesisCheck = ref.watch(
      chatOverlayPendingGenesisCheckProvider,
    );
    final isInGenesisFlow =
        v3State != GenesisV3State.notStarted || pendingGenesisCheck;

    // Loading state: pending genesis check — show a loading dots bubble
    // immediately so the user gets instant visual feedback (like PvE does).
    if (pendingGenesisCheck) {
      return _buildGenesisLoadingBubble(headerHeight);
    }

    // Empty state: genesis active but no scenario yet → blank
    if (ref.watch(chatOverlayMessagesProvider).isEmpty && isInGenesisFlow) {
      return const SizedBox.shrink();
    }

    // Normal chat message list
    return _buildChatList(headerHeight);
  }

  /// Animated three-dots loading bubble shown immediately when Genesis opens
  /// while the first API call (interact step:0) is in-flight.
  Widget _buildGenesisLoadingBubble(double headerHeight) {
    final screenWidth = MediaQuery.of(context).size.width;
    return ListView(
      controller: _scrollController,
      padding: EdgeInsets.fromLTRB(16, headerHeight + 16.0, 16, 16),
      physics: const NeverScrollableScrollPhysics(),
      children: [_buildAgentThinkingRow(screenWidth)],
    );
  }

  Widget _buildAgentThinkingRow(double screenWidth) {
    return Padding(
      padding: const EdgeInsets.only(bottom: ChatConstants.overlayMessageGap),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth:
                screenWidth * ChatConstants.overlayAgentBubbleMaxWidthFraction,
            minWidth: 100.0,
          ),
          child: const IntrinsicWidth(child: AgentThinkingBubble()),
        ),
      ),
    );
  }

  bool _isCinematicAgentReply(ChatMessage message) {
    if (message.isUser) {
      return false;
    }
    // LiveKit streaming replies use a plain bubble so text is visible immediately.
    if (message.metadata?[ChatConstants.agentReplyStreamingKey] == true) {
      return false;
    }
    return ref
        .read(chatOverlayNotifierProvider.notifier)
        .isLiveCinematicMessage(message.id);
  }

  bool _isAgentReplyStreaming(ChatMessage message) {
    return message.metadata?[ChatConstants.agentReplyStreamingKey] == true;
  }

  // Conversation / capture bubbles have no tail — same gap for both sides.
  double _messageRowBottomPadding(ChatMessage message) {
    return ChatConstants.overlayMessageGap;
  }

  String _messagesFingerprint(List<ChatMessage> items) {
    if (items.isEmpty) {
      return 'empty';
    }
    return items
        .map(
          (m) =>
              '${m.id}:${m.content.length}:${m.isTyping == true}:${m.metadata?[ChatConstants.agentReplyStreamingKey]}:${m.metadata?[ChatConstants.userTranscriptStreamingKey]}',
        )
        .join('|');
  }

  Widget _wrapMessageRowMorph({
    required int index,
    required ChatMessage message,
    required Widget child,
  }) {
    final uiState = ref.read(chatOverlayUiStateProvider);
    if (uiState == ChatOverlayState.expanded) {
      return child;
    }
    // Close must fade the current (latest) view — do not stagger rows back
    // through the oldest message while the overlay is reversing.
    if (_isTranscriptCollapsing) {
      return child;
    }
    final messageCount = ref.read(chatOverlayMessagesProvider).length;
    if (messageCount <= 2) {
      return child;
    }
    return AnimatedBuilder(
      animation: _transitionController,
      child: child,
      builder: (context, child) {
        final t = _messageRowMorphOpacity(index, message);
        final dy = lerpDouble(16, 0, t) ?? 0;
        return Opacity(
          opacity: t,
          child: Transform.translate(offset: Offset(0, dy), child: child),
        );
      },
    );
  }

  /// True when the latest user turn already has a visible assistant reply row.
  /// Morph fade-in is for expand animation only — never hide live reply text.
  double _messageRowMorphOpacity(int index, ChatMessage message) {
    final uiState = ref.read(chatOverlayUiStateProvider);
    if (uiState == ChatOverlayState.expanded) {
      return 1.0;
    }
    if (_transitionController.status == AnimationStatus.completed) {
      return 1.0;
    }
    if (ref.read(chatOverlayMessagesProvider).length <= 2) {
      return 1.0;
    }
    if (!message.isUser &&
        (message.content.trim().isNotEmpty ||
            message.metadata?[ChatConstants.agentReplyStreamingKey] == true)) {
      return 1.0;
    }
    final rank = index + 1;
    final start = 0.40 + (rank * 0.06);
    final end = (start + 0.22).clamp(0.0, 1.0);
    return ((_morphAnimation.value - start) / (end - start)).clamp(0.0, 1.0);
  }

  Widget _buildChatList(double headerHeight) {
    final items = ref.watch(chatOverlayMessagesProvider);
    final toolLabel = ref.watch(agentToolActivityProvider);
    final phase = ref.watch(conversationCoordinatorProvider);
    // Mid-sentence pause: user turn still open — never show thinking row.
    final userTurnOpen =
        phase == ConversationPhase.userSpeaking ||
        phase == ConversationPhase.awaitingUserSpeech;
    final showToolThinking =
        !userTurnOpen && toolLabel != null && toolLabel.isNotEmpty;
    final fingerprint =
        '${_messagesFingerprint(items)}|tool:${toolLabel ?? ""}';

    if (_lastChatFingerprint != fingerprint) {
      _lastChatFingerprint = fingerprint;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _scrollToBottom(animated: _isSettledExpandedTranscript());
        }
      });
    }

    final itemCount = items.length + (showToolThinking ? 1 : 0);

    if (itemCount > _lastActiveChatMessageCount) {
      _lastActiveChatMessageCount = itemCount;
      _scrollToBottom(animated: _isSettledExpandedTranscript());
    }

    final screenWidth = MediaQuery.of(context).size.width;

    final bubbleTheme = ChatBubbleTheme.forContext(context);
    final userBg = bubbleTheme.userBackground;
    final userText = bubbleTheme.userText;

    // The mini app run line sits above the dock: leave room so it never
    // covers the newest message.
    final bottomPad =
        _dockClearance() +
        (ref.watch(miniAppRunChipVisibleProvider)
            ? MiniAppRunChip.slotHeight
            : 0);

    return ListView.builder(
      key: _expandedTranscriptListKey,
      controller: _scrollController,
      reverse: true,
      padding: TranscriptListLayout.reversePadding(
        headerHeight: headerHeight,
        bottomPad: bottomPad,
      ),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      addRepaintBoundaries: false,
      itemCount: itemCount,
      // A new row shifts every older row's index (newest is index 0). Rows
      // keep their state by key, so earlier replies do not rebuild and fade
      // their lines in again on every new message.
      findChildIndexCallback: (key) {
        if (key is! ValueKey<String>) {
          return null;
        }
        if (key.value == _thinkingRowKey) {
          return showToolThinking ? 0 : null;
        }
        final messageIndex = items.indexWhere(
          (m) => _messageRowKey(m) == key.value,
        );
        if (messageIndex < 0) {
          return null;
        }
        return TranscriptListLayout.reverseChildIndexForMessage(
          messageIndex: messageIndex,
          messageCount: items.length,
          showToolThinking: showToolThinking,
        );
      },
      itemBuilder: (context, index) {
        final messageIndex = TranscriptListLayout.messageIndexForReverseChild(
          childIndex: index,
          messageCount: items.length,
          showToolThinking: showToolThinking,
        );
        if (messageIndex == null) {
          return KeyedSubtree(
            key: const ValueKey<String>(_thinkingRowKey),
            child: _buildAgentThinkingRow(screenWidth),
          );
        }
        return KeyedSubtree(
          key: ValueKey<String>(_messageRowKey(items[messageIndex])),
          child: _buildChatMessageRow(
            items: items,
            index: messageIndex,
            visualIndex: index,
            screenWidth: screenWidth,
            userBg: userBg,
            userText: userText,
            bubbleTheme: bubbleTheme,
          ),
        );
      },
    );
  }

  static const String _thinkingRowKey = 'row-thinking';

  static String _messageRowKey(ChatMessage message) => 'row-${message.id}';

  Widget _buildChatMessageRow({
    required List<ChatMessage> items,
    required int index,
    required int visualIndex,
    required double screenWidth,
    required Color userBg,
    required Color userText,
    required ChatBubbleTheme bubbleTheme,
  }) {
    final message = items[index];
    final isUser = message.isUser;

    if (message.isImage) {
      return KeyedSubtree(
        key: ValueKey<String>('image-${message.id}'),
        child: _wrapMessageRowMorph(
          index: visualIndex,
          message: message,
          child: ChatImageMessageRow(
            message: message,
            screenWidth: screenWidth,
          ),
        ),
      );
    }

    if (!isUser && _isCinematicAgentReply(message)) {
      final overlayNotifier = ref.read(chatOverlayNotifierProvider.notifier);
      final fontSize = AppConstants.getResponsiveFontSize(12.0, context);
      final voiceUnavailable =
          message.metadata?[ChatConstants.agentReplyVoiceUnavailableKey] ==
          true;
      final cinematicBubble = AgentCinematicReplyBubble(
        key: ValueKey<String>('cinematic-${message.id}'),
        messageId: message.id,
        content: message.content,
        isStreaming: _isAgentReplyStreaming(message),
        fontSize: fontSize,
        initialRevealedChars: overlayNotifier.liveCinematicRevealProgress(
          message.id,
        ),
        onRevealProgress: (chars) {
          overlayNotifier.updateLiveCinematicRevealProgress(message.id, chars);
        },
      );

      return KeyedSubtree(
        key: ValueKey<String>('cinematic-${message.id}'),
        child: Padding(
          padding: EdgeInsets.only(bottom: _messageRowBottomPadding(message)),
          child: _wrapMessageRowMorph(
            index: visualIndex,
            message: message,
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      screenWidth *
                      ChatConstants.overlayAgentBubbleMaxWidthFraction,
                  minWidth: 100.0,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cinematicBubble,
                    if (voiceUnavailable) const AgentVoiceUnavailableHint(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    if (!isUser) {
      if (message.content.trim().isEmpty &&
          message.metadata?[ChatConstants.agentReplyStreamingKey] != true &&
          !_isCinematicAgentReply(message)) {
        return const SizedBox.shrink();
      }

      final fontSize = AppConstants.getResponsiveFontSize(12.0, context);
      final overlayTheme = ChatBubbleTheme.forOverlay(context);
      final agentText = message.content.trim();
      final voiceUnavailable =
          message.metadata?[ChatConstants.agentReplyVoiceUnavailableKey] ==
          true;
      final streaming = _isAgentReplyStreaming(message);
      return _wrapMessageRowMorph(
        index: visualIndex,
        message: message,
        child: Padding(
          padding: EdgeInsets.only(bottom: _messageRowBottomPadding(message)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    screenWidth *
                    ChatConstants.overlayAgentBubbleMaxWidthFraction,
                minWidth: 100.0,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FloatingChatBubble(
                    message: agentText,
                    messageCount: 0,
                    minHeight: 76.0,
                    onTap: () {},
                    isOpen: true,
                    maxLines: null,
                    fontSize: fontSize,
                    showBadge: false,
                    showTail: false,
                    tailBottomOffset: 0,
                    wrapIntrinsicHeight: false,
                    backgroundColor: overlayTheme.aiBackground,
                    textColor: overlayTheme.aiText,
                    borderColor: overlayTheme.border,
                    // A streaming reply fades in line by line as each line
                    // completes; a settled reply shows at once.
                    customMessageBuilder: (style) => LineRevealText(
                      text: agentText,
                      holdLastLine: streaming,
                      fadeNewLines: streaming,
                      style: style,
                    ),
                  ),
                  if (voiceUnavailable) const AgentVoiceUnavailableHint(),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final fontSize = AppConstants.getResponsiveFontSize(12.0, context);

    // Listening / streaming only on the newest live STT row — never sticky.
    String? latestUserId;
    for (final m in ref.read(chatOverlayMessagesProvider).reversed) {
      if (m.isUser) {
        latestUserId = m.id;
        break;
      }
    }
    final userStreaming =
        message.id == latestUserId &&
        message.metadata?[ChatConstants.userTranscriptStreamingKey] == true;
    // fullOnDevice: empty streaming row → same thinking-dots pill as left,
    // right-aligned (no blank FloatingChatBubble).
    final onDeviceListeningPlaceholder =
        userStreaming && message.content.trim().isEmpty;
    if (onDeviceListeningPlaceholder) {
      return Padding(
        padding: EdgeInsets.only(bottom: _messageRowBottomPadding(message)),
        child: _wrapMessageRowMorph(
          index: visualIndex,
          message: message,
          child: Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth:
                    screenWidth *
                    ChatConstants.overlayThinkingBubbleMaxWidthFraction,
                minWidth: 100.0,
              ),
              child: const IntrinsicWidth(child: UserListeningBubble()),
            ),
          ),
        ),
      );
    }

    // fullOnDevice note transcript: speaker name above the row. "You" keeps
    // the user side; other people sit left in agent colors (no tail).
    final captureSpeaker =
        message.metadata?[ChatConstants.captureSpeakerKey] as String?;
    final captureOther =
        captureSpeaker != null &&
        captureSpeaker != ChatConstants.captureSpeakerYouLabel;
    final overlayTheme = ChatBubbleTheme.forOverlay(context);

    // ValueKey only — GlobalKey on list rows collided with collapsed/expanded
    // overlays and caused Duplicate GlobalKeys + null scroll contexts.
    final bubble = FloatingChatBubble(
      key: ValueKey<String>('user-${message.id}'),
      message: message.content,
      messageCount: 0,
      width: null,
      height: null,
      minHeight: 76.0,
      onTap: () {},
      isOpen: true,
      maxLines: null,
      fontSize: fontSize,
      showBadge: false,
      showTail: false,
      tailBottomOffset: 0,
      wrapIntrinsicHeight: false,
      backgroundColor: captureOther ? overlayTheme.aiBackground : userBg,
      textColor: captureOther ? overlayTheme.aiText : userText,
      borderColor: bubbleTheme.border,
    );

    return Padding(
      padding: EdgeInsets.only(bottom: _messageRowBottomPadding(message)),
      child: _wrapMessageRowMorph(
        index: visualIndex,
        message: message,
        child: Align(
          alignment: captureOther
              ? Alignment.centerLeft
              : Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth:
                  screenWidth *
                  ChatConstants.overlayAgentBubbleMaxWidthFraction,
              minWidth: 100.0,
            ),
            child: IntrinsicWidth(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: captureOther
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  if (captureSpeaker != null)
                    CaptureSpeakerLabel(name: captureSpeaker),
                  bubble,
                  if (userStreaming) const UserTranscribingHint(),
                  // Typed send held or refused while the room is down.
                  if (message.id == latestUserId && !captureOther)
                    UserSendStatusHint(messageText: message.content.trim()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Input is intentionally not rendered here.
  //
  // The app has one persistent bottom rail input owned by NavigationShell so it
  // stays consistent across all main pages.

  /// Build cinematic text display with typing animation
  /// Used for completion messages after questionnaire ends
  Widget _buildCinematicTextDisplay(
    double headerHeight,
    double keyboardHeight,
  ) {
    return CinematicTextView(
      headerHeight: headerHeight,
      opacity: _cinematicOpacity,
      text: _cinematicTypingText,
      revealedChars: _cinematicTypingIndex,
      typingDone: _cinematicTypingDone,
    );
  }
}
