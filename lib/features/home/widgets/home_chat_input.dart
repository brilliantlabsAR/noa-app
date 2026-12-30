import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/controllers/livekit_controller.dart';
import 'package:noa/core/constants/header_brand_constants.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/providers/glassless_mode_provider.dart';
import 'package:noa/core/providers/page_controller_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/bluetooth/providers/noa_session_readiness_provider.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/widgets/noa_chat_input_bar.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/library/providers/library_search_query_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_keys_provider.dart';
import 'package:noa/features/onboarding/providers/coach_walkthrough_search_focus_provider.dart';
import 'package:noa/features/onboarding/providers/post_tab_walkthrough_provider.dart';
import 'package:noa/features/onboarding/providers/coach_mark_text_input_preview_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/home/services/mic_session_orchestrator.dart';
import 'package:noa/features/home/widgets/home_talk_disc.dart';
import 'package:noa/features/home/widgets/mini_apps_search_bar.dart';
import 'package:noa/features/tune/providers/settings_overlay_provider.dart';
import 'package:noa/features/world/providers/map_search_provider.dart';
import 'package:noa/features/world/widgets/map_friend_typeahead.dart';
import 'package:noa/widgets/global/home_action_capsule.dart';
import 'package:noa/widgets/local_notification_overlay.dart';

/// A persistent input widget displayed on the home page and map page above the
/// bottom navigation bar.
///
/// Behaviors:
/// - Home/Avatar: Sends messages to Noa.
/// - Map: Performs contextual map search.
/// - Programs: Searches apps/programs (Library/Store).
class HomeChatInput extends ConsumerStatefulWidget {
  final bool isMapMode;
  final bool isProgramsMode;

  /// Opened from the Home dock to type: the keyboard comes up at once.
  final bool autofocus;

  /// Typing from the Home dock is over: sent, or the keyboard went away
  /// with nothing typed. The dock comes back.
  final VoidCallback? onTypingDone;

  const HomeChatInput({
    super.key,
    this.isMapMode = false,
    this.isProgramsMode = false,
    this.autofocus = false,
    this.onTypingDone,
  });

  @override
  ConsumerState<HomeChatInput> createState() => _HomeChatInputState();
}

class _HomeChatInputState extends ConsumerState<HomeChatInput> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  bool _isProcessing = false;
  bool _mapHasFocus = false;

  /// True while we are programmatically calling controller.clear() so that
  /// _onTextChanged / _handleFocusChange don't fire spurious searches.
  bool _suppressTextChanges = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
    _controller.addListener(_onTextChanged);
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _focusNode.requestFocus();
        }
      });
    }
  }

  @override
  void didUpdateWidget(HomeChatInput oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Clear input and state when switching modes (tabs)
    if (widget.isMapMode != oldWidget.isMapMode ||
        widget.isProgramsMode != oldWidget.isProgramsMode) {
      _suppressTextChanges = true;
      _controller.clear();
      _focusNode.unfocus();
      _suppressTextChanges = false;

      // Defer state updates to avoid unsafe ref access during build/update
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }

        // If leaving Programs mode, clear search query
        if (oldWidget.isProgramsMode && !widget.isProgramsMode) {
          ref.read(librarySearchQueryProvider.notifier).clear();
        }

        // If leaving Map mode, clear map search
        if (oldWidget.isMapMode && !widget.isMapMode) {
          ref.read(mapSearchProvider.notifier).clearSearch();
        }
      });
    }
  }

  void _onTextChanged() {
    if (_suppressTextChanges) {
      return;
    }
    if (widget.isMapMode) {
      // Defer the provider write past the current build phase.
      Future(() {
        if (mounted && !_suppressTextChanges) {
          ref.read(mapSearchProvider.notifier).onQueryChanged(_controller.text);
        }
      });
      return;
    }

    if (!widget.isProgramsMode) {
      return;
    }

    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (mounted) {
        _performAppsSearch(_controller.text);
      }
    });
  }

  void _handleFocusChange() {
    final typingDone = widget.onTypingDone;
    if (typingDone != null &&
        !_focusNode.hasFocus &&
        !_isProcessing &&
        _controller.text.trim().isEmpty) {
      if (widget.isMapMode) {
        // Friend search from the dock: drop its suggestions too.
        Future(() {
          if (mounted) {
            ref.read(mapSearchProvider.notifier).clearSearch();
          }
        });
      }
      typingDone();
      return;
    }
    if (!widget.isMapMode) {
      return;
    }
    if (_suppressTextChanges) {
      return;
    }
    if (_mapHasFocus == _focusNode.hasFocus) {
      return;
    }
    final gained = _focusNode.hasFocus;
    setState(() => _mapHasFocus = gained);
    if (gained) {
      Future(() {
        if (!mounted) {
          return;
        }
        final existing = _controller.text.trim();
        if (existing.isNotEmpty) {
          ref.read(mapSearchProvider.notifier).onQueryChanged(existing);
        } else {
          // Search starts empty until ≥2 chars (game search / WS).
          ref.read(mapSearchProvider.notifier).loadInitial();
        }
      });
    } else {
      Future(() {
        if (!mounted) {
          return;
        }
        ref.read(mapSearchProvider.notifier).clearSearch();
        final flow = ref.read(postTabWalkthroughProvider).flow;
        if (flow == PostTabInviteFlow.postGenesisSearchDismiss) {
          ref
              .read(postTabWalkthroughProvider.notifier)
              .markPostGenesisPinchLocalAfterSearch();
        }
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode
      ..removeListener(_handleFocusChange)
      ..dispose();
    super.dispose();
  }

  Future<void> _sendMessage(String message) async {
    final trimmedMessage = message.trim();
    if (trimmedMessage.isEmpty || _isProcessing) {
      return;
    }

    final promptInput = ref.read(overlayPromptInputProvider);
    if (promptInput.kind == OverlayPromptInputKind.encounterAccept &&
        promptInput.inputVisible) {
      _controller.clear();
      ref
          .read(overlayPromptInputProvider.notifier)
          .submitManual(trimmedMessage);
      return;
    }

    // Combat move: one path to [selectMove] — never LiveKit.
    final encounterNotifier = ref.read(encounterControllerProvider.notifier);
    final combatPromptInput = ref.read(overlayPromptInputProvider);
    if (combatPromptInput.kind == OverlayPromptInputKind.encounterMove &&
        combatPromptInput.inputVisible) {
      ref
          .read(overlayPromptInputProvider.notifier)
          .submitManual(trimmedMessage);
      if (ref.read(encounterControllerProvider).combatStep ==
          EncounterCombatStep.playerWindup) {
        _controller.clear();
      }
      return;
    }

    // Tap-only question: the option buttons are the input, typed text is not
    // an answer (and must not leak into the Noa chat mid-encounter).
    final encounter = ref.read(encounterControllerProvider);
    if (encounter.answersByOptions &&
        encounter.combatStep == EncounterCombatStep.pickingMove) {
      return;
    }

    if (encounterNotifier.submitCombatMoveFromText(trimmedMessage)) {
      _controller.clear();
      ref.read(overlayPromptInputProvider.notifier).reset();
      return;
    }

    // Avatar evolution Q&A and the name prompt: answers go through the shared
    // prompt input.
    if (ref.read(evolutionNotifierProvider).isConversationActive ||
        ref.read(namePromptNotifierProvider).isConversationActive) {
      _controller.clear();
      ref
          .read(overlayPromptInputProvider.notifier)
          .submitManual(trimmedMessage);
      return;
    }

    // Check if we're in Genesis questionnaire mode
    final overlayData = ref.read(chatOverlayNotifierProvider);
    if (overlayData.showingQuestionnaire) {
      // Block during forge / hatch meet / reveal — not during step-10 naming.
      final atGenesisNameStep =
          overlayData.v3CurrentStep >= GenesisV3Steps.nameStep;
      final blockGenesisSubmit =
          overlayData.v3State == GenesisV3State.readyToHatch ||
          (overlayData.v3State == GenesisV3State.hatched && !atGenesisNameStep);
      if (blockGenesisSubmit) {
        _controller.clear();
        return;
      }
      _controller.clear();
      ref
          .read(overlayPromptInputProvider.notifier)
          .submitManual(trimmedMessage);
      return;
    }

    // ── Check NOA session before processing (Halo or Phone) ──
    final phoneMode = ref.read(glasslessModeNotifierProvider);
    final readiness = ref.read(noaSessionReadinessProvider);
    if (!readiness.isSessionReady) {
      // Keep the typed text — nothing was sent, the user retries once Noa is
      // ready (a LiveKit reconnect lands here too).
      _focusNode.unfocus(); // Dismiss keyboard smoothly first

      if (readiness.isStarting) {
        LocalNotification.showError(
          'Noa is still starting — try again in a moment.',
          duration: const Duration(seconds: 3),
        );
        return;
      }

      LocalNotification.showError(
        phoneMode
            ? 'Start a Phone voice session in Settings before messaging Noa.'
            : 'Connect Halo in Settings before messaging Noa.',
        duration: const Duration(seconds: 4),
      );

      Future.delayed(const Duration(milliseconds: 100), () {
        if (mounted) {
          ref
              .read(settingsOverlayOpenProvider.notifier)
              .openWithTargetPx(2000.0);
        }
      });
      return;
    }

    setState(() {
      _isProcessing = true;
    });

    _controller.clear();

    try {
      // sendChatText handles auto-switch to conversing if needed
      await ref
          .read(liveKitControllerProvider.notifier)
          .sendChatText(trimmedMessage);
      // Typed to start the talk: stay in typing (box and keyboard up) while
      // Noa answers; ✕, or tapping away with nothing typed, closes it.
      if (mounted && widget.onTypingDone != null && !_focusNode.hasFocus) {
        _focusNode.requestFocus();
      }
    } catch (e) {
      if (mounted) {
        LocalNotification.showError(
          'Failed to send message. Please try again.',
          duration: const Duration(seconds: 4),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
        });
      }
    }
  }

  Future<void> _performAppsSearch(String query) async {
    final trimmed = query.trim();

    // Allow empty to reset search.
    ref.read(librarySearchQueryProvider.notifier).setQuery(trimmed);
  }

  void _onVoiceTap() {
    FocusScope.of(context).unfocus();
    unawaited(ref.read(micSessionOrchestratorProvider).handleMicTap());
  }

  @override
  Widget build(BuildContext context) {
    final isMap = widget.isMapMode;
    final isPrograms = widget.isProgramsMode;

    final tutorialState = ref.watch(noaTutorialProvider);
    final coachMarkInputPreview = ref.watch(coachMarkTextInputPreviewProvider);
    // Map Search Friends stays visible during walkthrough (coach marks layer
    // on top). Hide Talk-to-Noa / programs bars unless the coach spotlights
    // the input itself.
    if (tutorialState.isActive && !coachMarkInputPreview && !widget.isMapMode) {
      return const SizedBox.shrink();
    }

    // Hide the search bar entirely while the Create New App modal is open.
    final isCreatingProgram = ref.watch(libraryCreatingProgramProvider);
    if (isPrograms && isCreatingProgram) {
      return const SizedBox.shrink();
    }

    // Narrow overlay selects — avoid rebuild on every chat message/stream tick.
    final isQuestionnaire = ref.watch(
      chatOverlayNotifierProvider.select(
        (overlay) => overlay.showingQuestionnaire,
      ),
    );
    final isOverlayVisible = ref.watch(
      chatOverlayNotifierProvider.select(
        (overlay) => overlay.state != ChatOverlayState.hidden,
      ),
    );
    final cinematicText = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.cinematicText),
    );
    final genesisHatchMeetPrompt = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.genesisHatchMeetPrompt),
    );
    final genesisHatchRevealPending = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.genesisHatchRevealPending),
    );
    final v3CurrentStep = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.v3CurrentStep),
    );
    final pendingGenesisCheck = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.pendingGenesisCheck),
    );
    final v3State = ref.watch(
      chatOverlayNotifierProvider.select((o) => o.v3State),
    );
    // Disable input entry during cinematic-only phases (XP pending, hatch wait)
    final isCinematic =
        isOverlayVisible && cinematicText != null && !isQuestionnaire;

    final genesisAnswerUiReady = ref.watch(
      overlayPromptInputProvider.select((p) => p.genesisInputReady),
    );
    final promptHint = ref.watch(
      overlayPromptInputProvider.select((p) => p.hint),
    );
    final promptListening = ref.watch(
      overlayPromptInputProvider.select((p) => p.isListening),
    );
    final promptActive = ref.watch(
      overlayPromptInputProvider.select((p) => p.isActive),
    );
    final hideGenesisInput = isQuestionnaire && !genesisAnswerUiReady;
    // Evolution Q&A mirrors Genesis: field appears once the question typed.
    // The name prompt is the same avatar Q&A, so it shares these flags.
    final isNamePrompt = ref.watch(
      namePromptNotifierProvider.select((p) => p.isConversationActive),
    );
    final isEvolution =
        isNamePrompt ||
        ref.watch(
          evolutionNotifierProvider.select((e) => e.isConversationActive),
        );
    final evolutionPending = isNamePrompt
        ? ref.watch(namePromptNotifierProvider.select((p) => p.pendingCheck))
        : ref.watch(evolutionNotifierProvider.select((e) => e.pendingCheck));
    final evolutionAnswerUiReady = ref.watch(
      overlayPromptInputProvider.select(
        (p) => isNamePrompt ? p.namePromptInputReady : p.evolutionInputReady,
      ),
    );
    final hideEvolutionInput = isEvolution && !evolutionAnswerUiReady;
    final isEvolutionLocked =
        isEvolution && (evolutionPending || !evolutionAnswerUiReady);
    final inHatchMeetOrReveal =
        isQuestionnaire &&
        (genesisHatchMeetPrompt != null || genesisHatchRevealPending);
    final atGenesisNameStep =
        isQuestionnaire && v3CurrentStep >= GenesisV3Steps.nameStep;
    final isGenesisLocked =
        isQuestionnaire &&
        (pendingGenesisCheck ||
            v3State == GenesisV3State.readyToHatch ||
            (v3State == GenesisV3State.hatched &&
                inHatchMeetOrReveal &&
                !atGenesisNameStep) ||
            !genesisAnswerUiReady);

    // Challenge wizard: a single quiz card — nothing to type, no input bar.
    final isWizard = ref.watch(
      challengeWizardProvider.select((wizard) => wizard.isActive),
    );
    ref.listen<int>(coachWalkthroughSearchFocusBumpProvider, (prev, next) {
      if (!widget.isMapMode && !widget.isProgramsMode) {
        return;
      }
      if (next == 0) {
        return;
      }
      if (prev != null && next <= prev) {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        _focusNode.requestFocus();
      });
    });

    final isEncounterCombatMove = ref.watch(
      encounterControllerProvider.select(
        (state) =>
            state.status == EncounterStatus.combat &&
            state.combatStep == EncounterCombatStep.pickingMove &&
            !state.isPendingLoad,
      ),
    );
    final useMapSearch = isMap;

    final encounterMoveCue = ref.watch(
      encounterControllerProvider.select((s) => s.currentMovePrompt),
    );
    final hint = useMapSearch
        ? 'Search Friends...'
        : isPrograms
        ? 'Search apps...'
        : isEncounterCombatMove
        ? (promptHint.isNotEmpty
              ? promptHint
              : (encounterMoveCue?.trim().isNotEmpty == true
                    ? encounterMoveCue!.trim()
                    : InteractionConstants.encounterMoveDefaultHint))
        : promptListening && promptActive
        ? InteractionConstants.formListeningHint
        : isQuestionnaire || isEvolution
        ? promptHint
        : 'Type to Noa…';

    final searchState = useMapSearch ? ref.watch(mapSearchProvider) : null;
    final searchResults = searchState?.results ?? const [];
    final query = _controller.text;
    final tourFlow = ref.watch(
      postTabWalkthroughProvider.select((s) => s.flow),
    );
    final hideTourTypeahead =
        tourFlow == PostTabInviteFlow.postGenesisGlobalSearch ||
        tourFlow == PostTabInviteFlow.postGenesisSearchDismiss ||
        tourFlow == PostTabInviteFlow.postGenesisPinchLocalAfterSearch;

    // Show the typeahead as soon as the map input is focused.
    // Fresh-user tour: keep the empty list hidden so the spotlight is the field.
    final shouldShowTypeahead =
        useMapSearch && _mapHasFocus && !hideTourTypeahead;

    if (hideGenesisInput || hideEvolutionInput || isWizard) {
      return const SizedBox.shrink();
    }

    final isCoachMarkPreview = tutorialState.isActive && coachMarkInputPreview;

    // Talk To Noa and Search Friends both carry the voice mic (same connect /
    // converse behaviour on Local and Global); forms keep stop/send.
    final enableVoiceMic =
        !isPrograms &&
        !isEncounterCombatMove &&
        !isQuestionnaire &&
        !isGenesisLocked &&
        !isEvolution;

    // Form STT listening OR Talk To Noa conversing → show stop instead of mic.
    final formListening = promptListening && promptActive;
    final voice = watchHomeVoice(ref, enabled: enableVoiceMic);
    final voiceListening = voice.conversing;
    final showListeningStop = formListening || voiceListening;
    final micConnecting = voice.connecting;
    final micError = voice.error;

    return IgnorePointer(
      ignoring: isCoachMarkPreview,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Map friend typeahead ──
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SizeTransition(
                  sizeFactor: animation,
                  alignment: AlignmentDirectional.bottomStart,
                  child: child,
                ),
              );
            },
            child: shouldShowTypeahead
                // Part of the search field for the app-wide tap-outside
                // unfocus: scrolling or tapping the list keeps the keyboard
                // (and so the list) open. Taps elsewhere still dismiss.
                ? TextFieldTapRegion(
                    key: const ValueKey('map-friend-typeahead-region'),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: MapFriendTypeahead(
                        key: const ValueKey('map-friend-typeahead'),
                        query: query,
                        suggestions: searchResults,
                        onUserTap: (user) {
                          ref.read(mapProfileTapProvider.notifier).tap(user);
                          _focusNode.unfocus();
                          ref.read(mapSearchProvider.notifier).clearSearch();
                          _controller.clear();
                        },
                        onRequestDismiss: () {
                          _focusNode.unfocus();
                          ref.read(mapSearchProvider.notifier).clearSearch();
                          _controller.clear();
                        },
                      ),
                    ),
                  )
                : const SizedBox.shrink(
                    key: ValueKey('map-friend-typeahead-hidden'),
                  ),
          ),

          // ── Chat input bar ──
          // MiniApps: 🏠 · search · → candy bar (the Lab mockup).
          if (isPrograms)
            MiniAppsSearchBar(
              controller: _controller,
              focusNode: _focusNode,
              hintText: hint,
              onChanged: _performAppsSearch,
              onSearch: _performAppsSearch,
              homeHidden: HomeActionCapsule.miniAppsHomeHiddenFor(context, ref),
              onHome: () => ref
                  .read(pageControllerNavigatorProvider.notifier)
                  .animateToPage(HeaderBrandConstants.homePageIndex),
            )
          else
            KeyedSubtree(
              key: widget.isMapMode
                  ? ref.read(coachMarkKeysProvider).friendSearchFieldKey
                  : null,
              child: NoaChatInputBar(
                controller: _controller,
                focusNode: _focusNode,
                isSending: _isProcessing,
                isListening: showListeningStop,
                onStopListening: formListening
                    ? () => ref
                          .read(overlayPromptInputProvider.notifier)
                          .stopListening()
                    : voiceListening
                    ? _onVoiceTap
                    : null,
                onVoiceTap: enableVoiceMic ? _onVoiceTap : null,
                voiceConversing: voiceListening,
                micConnecting: micConnecting,
                micError: micError,
                isCinematicActive:
                    (isCinematic && !isEncounterCombatMove) ||
                    isGenesisLocked ||
                    isEvolutionLocked,
                hintText: hint,
                maxLines: 5,
                onChanged: isEncounterCombatMove
                    ? null
                    : useMapSearch
                    ? (q) =>
                          ref.read(mapSearchProvider.notifier).onQueryChanged(q)
                    : isPrograms
                    ? _performAppsSearch
                    : null,
                onTap: useMapSearch
                    ? () {
                        if (!_focusNode.hasFocus) {
                          _focusNode.requestFocus();
                        }
                      }
                    : (isPrograms ||
                          isEncounterCombatMove ||
                          (isCinematic && !isEncounterCombatMove) ||
                          isGenesisLocked ||
                          isEvolutionLocked)
                    ? null
                    // Talk to Noa: a tap brings back the kept transcript (Noa
                    // conversation or memory capture), if there is one.
                    : () => ref
                          .read(chatOverlayNotifierProvider.notifier)
                          .reopenTranscript(),
                onSend: useMapSearch
                    ? (q) =>
                          ref.read(mapSearchProvider.notifier).onQueryChanged(q)
                    : isPrograms
                    ? _performAppsSearch
                    : _sendMessage,
              ),
            ),
        ],
      ),
    );
  }
}
