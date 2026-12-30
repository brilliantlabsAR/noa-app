import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/widgets/encounter_cinematic_text.dart';
import 'package:noa/services/voice_activity_service.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overlay_prompt_input_provider.g.dart';

/// Which overlay flow owns the shared prompt input pipeline.
enum OverlayPromptInputKind {
  none,
  genesis,
  encounterMove,
  encounterAccept,

  /// Avatar evolution Q&A — same TTS-gate / form-fill path as [genesis].
  evolution,

  /// The avatar asking a player with no name for one.
  namePrompt,
}

/// Unified overlay answer UX: hide input until presentation + TTS (VAS), then
/// listen via form-fill STT, else manual entry.
class OverlayPromptInputState {
  const OverlayPromptInputState({
    this.kind = OverlayPromptInputKind.none,
    this.promptToken,
    this.inputVisible = false,
    this.isListening = false,
    this.sendGated = false,
    this.hint = InteractionConstants.moveInputHint,
  });

  final OverlayPromptInputKind kind;
  final String? promptToken;
  final bool inputVisible;
  final bool isListening;
  final bool sendGated;
  final String hint;

  bool get isActive => kind != OverlayPromptInputKind.none;
}

extension OverlayPromptInputGenesisX on OverlayPromptInputState {
  bool get isGenesisPrompt => kind == OverlayPromptInputKind.genesis;

  bool get genesisInputReady => isGenesisPrompt && inputVisible;

  bool get genesisListening => isGenesisPrompt && isListening;

  bool get isEvolutionPrompt => kind == OverlayPromptInputKind.evolution;

  bool get evolutionInputReady => isEvolutionPrompt && inputVisible;

  bool get namePromptInputReady =>
      kind == OverlayPromptInputKind.namePrompt && inputVisible;
}

@Riverpod(keepAlive: true)
class OverlayPromptInput extends _$OverlayPromptInput {
  static final _log = Logger('OverlayPromptInput');

  static const _acceptKeywords = InteractionConstants.challengeAcceptKeywords;
  static const _declineKeywords = InteractionConstants.challengeDeclineKeywords;

  @override
  OverlayPromptInputState build() {
    return const OverlayPromptInputState();
  }

  /// Clears session state and cancels in-flight STT.
  void reset() {
    _cancelListen();
    _clearLegacyGenesisChrome();
    state = const OverlayPromptInputState();
  }

  /// Cancels listen but keeps [kind] / token for debugging.
  void cancel() {
    _cancelListen();
    _clearLegacyGenesisChrome();
    state = OverlayPromptInputState(
      kind: state.kind,
      promptToken: state.promptToken,
    );
  }

  bool _encounterAllowsMoveInput() {
    final enc = ref.read(encounterControllerProvider);
    if (enc.status != EncounterStatus.combat) {
      return false;
    }
    if (enc.isPendingLoad) {
      return false;
    }
    if (enc.combatStep != EncounterCombatStep.pickingMove) {
      return false;
    }
    return true;
  }

  bool _encounterAllowsAcceptInput() {
    final enc = ref.read(encounterControllerProvider);
    if (enc.status != EncounterStatus.introPrompt) {
      return false;
    }
    if (enc.isPendingLoad) {
      return false;
    }
    if (enc.chatPhase != EncounterChatPhase.challengePrompt) {
      return false;
    }
    return true;
  }

  /// Call when [EncounterCinematicText] finishes for the current prompt line.
  void onCinematicTypingComplete({
    required OverlayPromptInputKind kind,
    required String promptToken,
    required bool Function() isStillValid,
    String? manualHint,
  }) {
    if (!isStillValid()) {
      return;
    }
    // Overlay prompts have no voice: the typed field opens once the line is
    // written.
    _setManualReady(kind, promptToken, manualHint: manualHint);
  }

  /// User stopped form-fill listen — cancel STT and show manual text entry.
  void stopListening() {
    if (!state.isListening || state.kind == OverlayPromptInputKind.none) {
      return;
    }
    final kind = state.kind;
    final token = state.promptToken;
    if (token == null) {
      return;
    }
    _log.info('[FormSTT] $kind: user stopped listening — manual fallback');
    _cancelListen();
    _setManualReady(kind, token);
  }

  /// Manual send from [NoaChatInputBar] / home field.
  void submitManual(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return;
    }
    switch (state.kind) {
      case OverlayPromptInputKind.genesis:
        unawaited(
          ref
              .read(chatOverlayNotifierProvider.notifier)
              .submitV3Answer(trimmed),
        );
        cancel();
      case OverlayPromptInputKind.evolution:
        unawaited(
          ref.read(evolutionNotifierProvider.notifier).submitAnswer(trimmed),
        );
        cancel();
      case OverlayPromptInputKind.namePrompt:
        unawaited(
          ref.read(namePromptNotifierProvider.notifier).submitAnswer(trimmed),
        );
        cancel();
      case OverlayPromptInputKind.encounterMove:
        if (!ref
            .read(encounterControllerProvider.notifier)
            .submitCombatMoveFromText(trimmed)) {
          _log.info(
            'submitManual(encounterMove) ignored: '
            'status=${ref.read(encounterControllerProvider).status} '
            'step=${ref.read(encounterControllerProvider).combatStep}',
          );
          return;
        }
        reset();
      case OverlayPromptInputKind.encounterAccept:
        if (!_encounterAllowsAcceptInput()) {
          return;
        }
        reset();
        final lower = trimmed.toLowerCase();
        if (_acceptKeywords.any(lower.contains)) {
          ref.read(encounterControllerProvider.notifier).acceptEncounterChat();
        } else if (_declineKeywords.any(lower.contains)) {
          ref.read(encounterControllerProvider.notifier).declineEncounterChat();
        }
      case OverlayPromptInputKind.none:
        break;
    }
  }

  String _hintFor(
    OverlayPromptInputKind kind, {
    required bool listening,
    String? manualHint,
  }) {
    if (listening) {
      return InteractionConstants.formListeningHint;
    }
    // Explicit hint wins (including empty = no server cue).
    if (manualHint != null) {
      return manualHint.trim();
    }
    // Keep the encounter cue when the caller omits a hint.
    if (kind == OverlayPromptInputKind.encounterMove) {
      final current = state.hint.trim();
      if (current.isNotEmpty &&
          current != InteractionConstants.formListeningHint) {
        return current;
      }
    }
    return switch (kind) {
      OverlayPromptInputKind.genesis => InteractionConstants.genesisAnswerHint,
      OverlayPromptInputKind.evolution =>
        InteractionConstants.evolutionAnswerHint,
      OverlayPromptInputKind.namePrompt =>
        InteractionConstants.namePromptAnswerHint,
      OverlayPromptInputKind.encounterMove =>
        InteractionConstants.moveInputHint,
      OverlayPromptInputKind.encounterAccept =>
        InteractionConstants.challengeAcceptManualInputHint,
      OverlayPromptInputKind.none => InteractionConstants.moveInputHint,
    };
  }

  void _setManualReady(
    OverlayPromptInputKind kind,
    String promptToken, {
    String? manualHint,
  }) {
    if (kind == OverlayPromptInputKind.encounterMove &&
        !_encounterAllowsMoveInput()) {
      return;
    }
    if (kind == OverlayPromptInputKind.encounterAccept &&
        !_encounterAllowsAcceptInput()) {
      return;
    }
    state = OverlayPromptInputState(
      kind: kind,
      promptToken: promptToken,
      inputVisible: true,
      isListening: false,
      sendGated: false,
      hint: _hintFor(kind, listening: false, manualHint: manualHint),
    );
    if (kind == OverlayPromptInputKind.genesis) {
      _syncLegacyGenesisChrome(listening: false, inputReady: true);
    }
  }

  void _clearLegacyGenesisChrome() {
    _syncLegacyGenesisChrome(listening: false, inputReady: false);
  }

  void _syncLegacyGenesisChrome({
    required bool listening,
    required bool inputReady,
  }) {
    final notifier = ref.read(chatOverlayNotifierProvider.notifier);
    notifier.setGenesisVasFormFillActive(listening);
    notifier.setGenesisAnswerInputReady(inputReady);
  }

  void _cancelListen() {
    try {
      ref.read(voiceActivityServiceProvider.notifier).cancelFormInputListen();
    } catch (_) {}
  }
}
