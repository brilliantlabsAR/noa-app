import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/controllers/display_controller.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/chat/services/genesis_halo_display.dart';
import 'package:noa/features/overlay/providers/overlay_prompt_input_provider.dart';
import 'package:noa/features/overlay/support/cinematic_line_gate.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

/// Read time for the narrator reaction after it finishes typing / speaking.
const Duration _reactionHoldAfterTyping = Duration(milliseconds: 2500);

/// Genesis bubble cinematic sequencing (typewriter + pauses + TTS idle).
///
/// Owned by [UniversalInteractionOverlay]; invalidated via [dispose] on unmount.
class GenesisOverlaySequence {
  GenesisOverlaySequence({
    required WidgetRef Function() ref,
    required bool Function() isMounted,
    required void Function(VoidCallback fn) rebuild,
  }) : _ref = ref,
       _isMounted = isMounted,
       _rebuild = rebuild;

  static final _log = Logger('GenesisOverlaySequence');

  final WidgetRef Function() _ref;
  final bool Function() _isMounted;
  final void Function(VoidCallback fn) _rebuild;

  String cinematicLine = '';
  int cinematicTick = 0;
  bool isSystemResponse = false;
  double bubbleOpacity = 0.0;
  int sequenceGeneration = 0;
  bool pendingSequence = false;
  bool completionFired = false;
  bool showCompletionThinking = false;
  bool lineArmsAnswerOnComplete = false;

  Completer<void>? _cinematicCompleter;

  /// Every bubble gets fully typed and read before the next sequence may
  /// replace it; see [CinematicLineGate].
  final CinematicLineGate _gate = CinematicLineGate(
    holdAfterTyping: _reactionHoldAfterTyping,
  );

  bool isGenerationActive(int generation) =>
      _isMounted() && generation == sequenceGeneration;

  void _safeRebuild(VoidCallback fn) {
    if (_isMounted()) {
      _rebuild(fn);
    }
  }

  /// Invalidates in-flight async work and unblocks any cinematic wait.
  void dispose() {
    sequenceGeneration++;
    abortCinematicWait();
    _gate.dispose();
    pendingSequence = false;
    lineArmsAnswerOnComplete = false;
  }

  void reset() {
    sequenceGeneration++;
    abortCinematicWait();
    _gate.release();
    cinematicLine = '';
    cinematicTick = 0;
    isSystemResponse = false;
    bubbleOpacity = 0.0;
    pendingSequence = false;
    completionFired = false;
    showCompletionThinking = false;
    lineArmsAnswerOnComplete = false;
    _deferOverlayPromptCancel();
  }

  /// [UniversalInteractionOverlay.build] calls [reset] when hatch prompts change;
  /// Riverpod must not be updated during build.
  void _deferOverlayPromptCancel() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_isMounted()) {
        return;
      }
      _ref().read(overlayPromptInputProvider.notifier).cancel();
    });
  }

  void abortCinematicWait() {
    final c = _cinematicCompleter;
    _cinematicCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete();
    }
  }

  void signalCinematicTyped(int completedTick) {
    final c = _cinematicCompleter;
    if (c == null || c.isCompleted) {
      return;
    }
    if (completedTick != cinematicTick) {
      return;
    }
    _cinematicCompleter = null;
    c.complete();
  }

  void runSequence({
    required String scenario,
    required String? systemResponse,
    required int embryoStage,
    bool isCompletion = false,
    bool isHatchMeetOnly = false,
    bool isNameFarewellOnly = false,
    VoidCallback? onHatchMeetComplete,
    VoidCallback? onNameFarewellComplete,
  }) {
    // Waits for the bubble on screen to be typed and read; the newest
    // request wins if several arrive meanwhile.
    unawaited(
      _gate.whenReadable(() {
        if (!_isMounted()) {
          return Future<void>.value();
        }
        final generation = ++sequenceGeneration;
        return _runAsync(
          scenario: scenario,
          systemResponse: systemResponse,
          embryoStage: embryoStage,
          generation: generation,
          isCompletion: isCompletion,
          isHatchMeetOnly: isHatchMeetOnly,
          isNameFarewellOnly: isNameFarewellOnly,
          onHatchMeetComplete: onHatchMeetComplete,
          onNameFarewellComplete: onNameFarewellComplete,
        );
      }),
    );
  }

  Future<bool> _presentCinematicLine(String line, int generation) async {
    if (!isGenerationActive(generation)) {
      return false;
    }
    final c = Completer<void>();
    _cinematicCompleter = c;
    _gate.lineStarted();
    _safeRebuild(() {
      cinematicTick++;
      cinematicLine = line;
    });
    await c.future;
    final active = isGenerationActive(generation);
    if (active) {
      _gate.lineTyped();
    } else {
      _gate.release();
    }
    return active;
  }

  Future<void> _runAsync({
    required String scenario,
    required String? systemResponse,
    required int embryoStage,
    required int generation,
    bool isCompletion = false,
    bool isHatchMeetOnly = false,
    bool isNameFarewellOnly = false,
    VoidCallback? onHatchMeetComplete,
    VoidCallback? onNameFarewellComplete,
  }) async {
    if (!isGenerationActive(generation)) {
      return;
    }
    abortCinematicWait();
    lineArmsAnswerOnComplete = false;
    _ref().read(overlayPromptInputProvider.notifier).cancel();
    _safeRebuild(() => pendingSequence = false);
    final notifier = _ref().read(chatOverlayNotifierProvider.notifier);
    notifier.clearLastPlayerAnswer();
    notifier.setNarrativeTyping(true);

    if (systemResponse != null && systemResponse.isNotEmpty) {
      lineArmsAnswerOnComplete = false;
      _safeRebuild(() => bubbleOpacity = 0.0);
      if (!await _pause(300, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      _safeRebuild(() {
        isSystemResponse = true;
        cinematicLine = '';
        bubbleOpacity = 0.0;
      });
      if (!await _pause(80, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      _safeRebuild(() => bubbleOpacity = 1.0);
      if (!await _pause(300, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      if (!await _presentCinematicLine(systemResponse, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      notifier.setDisplayedEmbryoStage(embryoStage);
      if (!await _waitBubbleTtsIdle(generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      // Let the reaction be read before it fades (also hatch-meet / farewell).
      if (!await _pause(_reactionHoldAfterTyping.inMilliseconds, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      _safeRebuild(() => bubbleOpacity = 0.0);
      if (!await _pause(300, generation)) {
        return _endNarrativeTyping(notifier, generation);
      }
      if (isHatchMeetOnly) {
        _endNarrativeTyping(notifier, generation);
        if (isGenerationActive(generation)) {
          onHatchMeetComplete?.call();
        }
        return;
      }
      if (isNameFarewellOnly) {
        _endNarrativeTyping(notifier, generation);
        if (isGenerationActive(generation)) {
          onNameFarewellComplete?.call();
        }
        return;
      }
    }

    if (isNameFarewellOnly) {
      _endNarrativeTyping(notifier, generation);
      if (isGenerationActive(generation)) {
        onNameFarewellComplete?.call();
      }
      return;
    }

    if (systemResponse == null || systemResponse.isEmpty) {
      notifier.setDisplayedEmbryoStage(embryoStage);
    }
    _safeRebuild(() {
      isSystemResponse = false;
      cinematicLine = '';
      bubbleOpacity = 0.0;
    });
    if (!await _pause(80, generation)) {
      return _endNarrativeTyping(notifier, generation);
    }
    _safeRebuild(() => bubbleOpacity = 1.0);
    if (!await _pause(300, generation)) {
      return _endNarrativeTyping(notifier, generation);
    }
    lineArmsAnswerOnComplete = !isCompletion && !isHatchMeetOnly;
    if (!await _presentCinematicLine(scenario, generation)) {
      return _endNarrativeTyping(notifier, generation);
    }
    _endNarrativeTyping(notifier, generation);

    if (isCompletion) {
      _safeRebuild(() => showCompletionThinking = true);
      return;
    }

    if (isHatchMeetOnly) {
      if (isGenerationActive(generation)) {
        onHatchMeetComplete?.call();
      }
      return;
    }

    if (_isMounted()) {
      await sendGenesisEmbryoStageToHalo(
        _ref().read(displayControllerProvider.notifier),
        embryoStage,
      );
    }
  }

  void _endNarrativeTyping(ChatOverlayNotifier notifier, int generation) {
    if (isGenerationActive(generation)) {
      notifier.setNarrativeTyping(false);
    }
  }

  Future<bool> _waitBubbleTtsIdle(int generation) {
    // Overlay bubbles never speak (no TTS in Genesis): nothing to wait for.
    return Future<bool>.value(isGenerationActive(generation));
  }

  Future<bool> _pause(int ms, int generation) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    return isGenerationActive(generation);
  }

  /// Final embryo (`stage_4`) → blast → hatched avatar, then name prompt.
  void runHatchRevealSequence({
    required Future<void> Function() onRevealComplete,
    bool glassesOnly = false,
  }) {
    // The meet line gets its read time before the blast takes the screen.
    unawaited(
      _gate.whenReadable(() {
        if (!_isMounted()) {
          return Future<void>.value();
        }
        final generation = ++sequenceGeneration;
        return _runHatchRevealAsync(
          generation: generation,
          onRevealComplete: onRevealComplete,
          glassesOnly: glassesOnly,
        );
      }),
    );
  }

  Future<void> _runHatchRevealAsync({
    required int generation,
    required Future<void> Function() onRevealComplete,
    bool glassesOnly = false,
  }) async {
    if (!isGenerationActive(generation)) {
      return;
    }
    abortCinematicWait();
    if (!glassesOnly) {
      _safeRebuild(() {
        pendingSequence = true;
        cinematicLine = '';
        bubbleOpacity = 0.0;
      });
    }

    final notifier = _ref().read(chatOverlayNotifierProvider.notifier);
    if (!glassesOnly) {
      notifier.setNarrativeTyping(true);
    }
    final finalEmbryo = GenesisV3Steps.embryoStageForPostStory();
    notifier.setDisplayedEmbryoStage(finalEmbryo);

    // Queued ahead of the avatar push (BLE sends are serialized), but the
    // phone blast must not wait on the Halo raster, which can sit behind a
    // busy bus (e.g. right after a reconnect).
    unawaited(
      sendGenesisEmbryoStageToHalo(
        _ref().read(displayControllerProvider.notifier),
        finalEmbryo,
      ),
    );

    final hatching = _ref().read(hatchingStateProvider.notifier);
    hatching.reset();
    hatching.startWaitingForAvatar();

    unawaited(() async {
      try {
        await _ref().read(profileProvider.notifier).reload();
      } catch (e) {
        _log.fine('[Genesis] Profile reload before hatch reveal: $e');
      }
      try {
        await _ref().read(currentUserAvatarNotifierProvider.notifier).refresh();
      } catch (e) {
        _log.fine('[Genesis] Avatar refresh before hatch reveal: $e');
      }
      invalidateHatchedAvatarCachesDeferred(
        isMounted: _isMounted,
        invalidate: () {
          _ref().invalidate(cachedAvatarBytesProvider);
          _ref().invalidate(cachedHappyBurstAvatarBytesProvider);
        },
      );
      unawaited(pushGenesisHatchAvatarToHalo(_ref(), invalidateCache: false));
    }());

    // Blast on phone immediately — do not block on Halo JPEG.
    hatching.startBlast();
    for (var attempt = 0; attempt < 40; attempt++) {
      if (!isGenerationActive(generation)) {
        return;
      }
      if (_ref().read(hatchingStateProvider) == HatchingPhase.idle) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }

    _endNarrativeTyping(notifier, generation);
    if (!glassesOnly) {
      _safeRebuild(() => pendingSequence = false);
    }

    if (isGenerationActive(generation)) {
      await onRevealComplete();
    }
  }
}
