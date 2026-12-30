import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_rules.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';

final _log = Logger('NamePromptNotifier');

/// The avatar asking a player with no name for a new one.
class NamePromptState {
  const NamePromptState({
    this.isConversationActive = false,
    this.question = '',
    this.questionTick = 0,
    this.lastPlayerAnswer,
    this.pendingCheck = false,
    this.saved = false,
  });

  /// The question is on screen in the overlay.
  final bool isConversationActive;

  /// The avatar's current line: the question, a refusal, or the thanks.
  final String question;

  /// Bumps whenever a new line is shown (typewriter key, input re-arm).
  final int questionTick;

  /// Player's blue bubble while the name is being saved.
  final String? lastPlayerAnswer;

  /// Save in flight: thinking dots, input hidden.
  final bool pendingCheck;

  /// The name was saved; [question] holds the thanks line.
  final bool saved;

  NamePromptState copyWith({
    bool? isConversationActive,
    String? question,
    int? questionTick,
    String? lastPlayerAnswer,
    bool clearLastPlayerAnswer = false,
    bool? pendingCheck,
    bool? saved,
  }) {
    return NamePromptState(
      isConversationActive: isConversationActive ?? this.isConversationActive,
      question: question ?? this.question,
      questionTick: questionTick ?? this.questionTick,
      lastPlayerAnswer: clearLastPlayerAnswer
          ? null
          : (lastPlayerAnswer ?? this.lastPlayerAnswer),
      pendingCheck: pendingCheck ?? this.pendingCheck,
      saved: saved ?? this.saved,
    );
  }
}

/// Asks a player whose name is empty (cleared by name moderation) for a new
/// one, once per app run. Closing it leaves the name empty ("Player") until
/// the next run asks again.
class NamePromptNotifier extends Notifier<NamePromptState> {
  /// Minimum time the player's answer bubble stays up before the reply.
  static const Duration playerAnswerWindup = Duration(seconds: 2);

  /// How long the thanks line stays before the overlay closes.
  static const Duration savedAutoClose = Duration(milliseconds: 2500);

  bool _askedThisRun = false;

  /// A close or sign-out during a save must not reopen a stale prompt.
  int _generation = 0;

  @override
  NamePromptState build() {
    ref.onDispose(() => _generation++);
    return const NamePromptState();
  }

  /// Opens the prompt if the player has no name and it was not asked yet
  /// this run. The caller checks that no other overlay is on screen.
  bool maybeStart() {
    if (_askedThisRun || state.isConversationActive) {
      return false;
    }
    if (!profileNeedsNewName(ref.read(profileProvider).value)) {
      return false;
    }
    _askedThisRun = true;
    _generation++;
    state = NamePromptState(
      isConversationActive: true,
      question: InteractionConstants.namePromptQuestion,
      questionTick: state.questionTick + 1,
    );
    return true;
  }

  Future<void> submitAnswer(String answer) async {
    final name = answer.trim();
    if (!state.isConversationActive ||
        state.pendingCheck ||
        state.saved ||
        name.isEmpty) {
      return;
    }
    final generation = _generation;
    state = state.copyWith(lastPlayerAnswer: name, pendingCheck: true);
    final started = DateTime.now();

    String line;
    var saved = false;
    try {
      final userId = ref.read(profileProvider).value?.userId;
      if (userId == null || userId.isEmpty) {
        throw StateError('No profile to save the name to');
      }
      final detail = await ref
          .read(profileManagerProvider.notifier)
          .updateProfile(userId, {'name': name});
      saved = true;
      line = InteractionConstants.namePromptSaved(detail.resolvedDisplayName);
    } catch (e) {
      _log.info('Name not saved: $e');
      line = namePromptLineForSaveError(e);
    }

    final elapsed = DateTime.now().difference(started);
    if (elapsed < playerAnswerWindup) {
      await Future<void>.delayed(playerAnswerWindup - elapsed);
    }
    if (!ref.mounted ||
        generation != _generation ||
        !state.isConversationActive) {
      return;
    }
    state = state.copyWith(
      question: line,
      questionTick: state.questionTick + 1,
      clearLastPlayerAnswer: true,
      pendingCheck: false,
      saved: saved,
    );
    if (saved) {
      unawaited(
        Future<void>.delayed(savedAutoClose, () {
          if (ref.mounted && generation == _generation) {
            dismiss();
          }
        }),
      );
    }
  }

  /// Closes the prompt (header X, another overlay, or after the thanks).
  void dismiss() {
    if (!state.isConversationActive) {
      return;
    }
    _generation++;
    state = NamePromptState(questionTick: state.questionTick);
  }
}

final namePromptNotifierProvider =
    NotifierProvider<NamePromptNotifier, NamePromptState>(
      NamePromptNotifier.new,
    );
