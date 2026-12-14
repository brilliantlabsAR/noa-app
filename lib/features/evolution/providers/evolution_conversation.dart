part of 'evolution_notifier.dart';

/// The overlay conversation of [EvolutionNotifier]: open / close, load the
/// questions, take the answers, retry, and the failed "try again?" card.
mixin _EvolutionConversation on Notifier<EvolutionState> {
  // Owned by [EvolutionNotifier] / [_EvolutionServerSync].
  int get _answerGeneration;
  set _answerGeneration(int value);
  EvolutionPendingStore get _store;
  DateTime? get _submittedAt;
  set _submittedAt(DateTime? value);
  Future<void> checkSubmittedNow();

  /// "Evolve?" callout tap / push tap: open the overlay conversation.
  ///
  /// Ready → fetch questions and ask the first one. Submitted / complete →
  /// show the waiting / completion bubble. Idle → no-op.
  void startConversation() {
    switch (state.phase) {
      case EvolutionPhase.idle:
        return;
      case EvolutionPhase.ready:
        if (state.failureNotice != null) {
          // "Evolution failed" callout: show why and ask "try again?".
          // [retryAfterFailure] / [dismiss] answer the card.
          state = state.copyWith(conversationOpen: true, clearError: true);
          return;
        }
        state = state.copyWith(conversationOpen: true, clearError: true);
        unawaited(_loadQuestions());
      case EvolutionPhase.loading:
      case EvolutionPhase.answering:
      case EvolutionPhase.submitting:
      case EvolutionPhase.submitted:
      case EvolutionPhase.complete:
        state = state.copyWith(
          conversationOpen: true,
          questionTick: state.questionTick + 1,
        );
        if (state.phase == EvolutionPhase.submitted) {
          _scheduleSubmittedAutoClose();
          // Tap on "Evolving…" / "tap to check" asks the server right away.
          unawaited(checkSubmittedNow());
        }
    }
  }

  /// Show the "avatar is changing" line briefly, then close the overlay so
  /// voice, standby and the map are not held while the server generates.
  /// Skipped if anything moved on (close, reset, completion) in the meantime.
  void _scheduleSubmittedAutoClose() {
    final generation = _answerGeneration;
    unawaited(
      Future<void>.delayed(EvolutionNotifier.submittedAutoClose).then((_) {
        if (!ref.mounted ||
            generation != _answerGeneration ||
            state.phase != EvolutionPhase.submitted ||
            !state.conversationOpen) {
          return;
        }
        dismiss();
      }),
    );
  }

  /// "Try again" on the failure card: the server handed the question back,
  /// so ask it again in the same open overlay.
  Future<void> retryAfterFailure() async {
    if (!state.showsFailure) {
      return;
    }
    _acknowledgeFailure();
    state = state.copyWith(
      conversationOpen: true,
      clearError: true,
      clearFailureNotice: true,
    );
    await _loadQuestions();
  }

  /// The user has seen the failure (either card choice, or header X): drop it
  /// from MMKV so the normal callout returns.
  void _acknowledgeFailure() {
    final id = state.pendingQuestionId;
    if (state.failureNotice == null || id == null) {
      return;
    }
    unawaited(
      _store.write(
        EvolutionPendingRecord(
          questionId: id,
          evolutionLevel: state.evolutionLevel ?? 0,
          submitted: false,
        ),
      ),
    );
  }

  Future<void> _loadQuestions() async {
    if (state.phase != EvolutionPhase.ready) {
      return;
    }
    state = state.copyWith(phase: EvolutionPhase.loading, clearError: true);
    try {
      final payload = await ref.read(evolutionRepositoryProvider).getQuestion();
      if (!ref.mounted) {
        return;
      }
      if (!state.conversationOpen) {
        state = state.copyWith(phase: EvolutionPhase.ready);
        return;
      }
      if (payload.questions.isEmpty) {
        state = state.copyWith(
          phase: EvolutionPhase.ready,
          error: InteractionConstants.evolutionNoQuestionsError,
        );
        return;
      }
      state = state.copyWith(
        phase: EvolutionPhase.answering,
        pendingQuestionId: payload.questionId,
        evolutionLevel: payload.evolutionLevel,
        question: payload,
        answers: List<String>.filled(payload.questions.length, ''),
        currentIndex: 0,
        clearLastPlayerAnswer: true,
        pendingCheck: false,
        questionTick: state.questionTick + 1,
      );
    } catch (e) {
      _log.warning('GET evolution question failed: $e');
      if (!ref.mounted) {
        return;
      }
      state = state.copyWith(
        phase: EvolutionPhase.ready,
        error: InteractionConstants.evolutionLoadError,
      );
    }
  }

  /// Player answered the current question (typed or form-fill STT).
  ///
  /// Shows the blue bubble, waits [playerAnswerWindup], then asks the next
  /// question; on the last one POSTs every answer and moves to submitted.
  Future<void> submitAnswer(String text) async {
    final answer = text.trim();
    final question = state.question;
    if (answer.isEmpty ||
        question == null ||
        state.phase != EvolutionPhase.answering ||
        state.pendingCheck) {
      return;
    }
    final index = state.currentIndex;
    final answers = List<String>.from(state.answers);
    if (index < 0 || index >= answers.length) {
      return;
    }
    answers[index] = answer;
    final generation = ++_answerGeneration;
    final isLast = index >= answers.length - 1;
    state = state.copyWith(
      answers: answers,
      lastPlayerAnswer: answer,
      pendingCheck: true,
      clearError: true,
      phase: isLast ? EvolutionPhase.submitting : EvolutionPhase.answering,
    );

    if (!isLast) {
      await Future<void>.delayed(EvolutionNotifier.playerAnswerWindup);
      if (generation != _answerGeneration || !state.conversationOpen) {
        return;
      }
      state = state.copyWith(
        currentIndex: index + 1,
        clearLastPlayerAnswer: true,
        pendingCheck: false,
        questionTick: state.questionTick + 1,
      );
      return;
    }

    final windup = Future<void>.delayed(EvolutionNotifier.playerAnswerWindup);
    try {
      await ref
          .read(evolutionRepositoryProvider)
          .submitAnswers(questionId: question.questionId, answers: answers);
      await windup;
      if (generation != _answerGeneration) {
        return;
      }
      _submittedAt = DateTime.now();
      state = state.copyWith(
        phase: EvolutionPhase.submitted,
        answers: answers,
        clearLastPlayerAnswer: true,
        pendingCheck: false,
        questionTick: state.questionTick + 1,
      );
      _scheduleSubmittedAutoClose();
      await _store.write(
        EvolutionPendingRecord(
          questionId: question.questionId,
          evolutionLevel: question.evolutionLevel,
          submitted: true,
          submittedAt: _submittedAt,
        ),
      );
    } catch (e) {
      _log.warning('POST evolution answer failed: $e');
      if (generation != _answerGeneration) {
        return;
      }
      state = state.copyWith(
        phase: EvolutionPhase.answering,
        clearLastPlayerAnswer: true,
        pendingCheck: false,
        error: InteractionConstants.evolutionSubmitError,
      );
    }
  }

  /// Retry after a load or submit error (error bubble "Retry").
  Future<void> retry() async {
    if (state.phase == EvolutionPhase.ready) {
      state = state.copyWith(clearError: true);
      await _loadQuestions();
      return;
    }
    if (state.phase == EvolutionPhase.answering && state.error != null) {
      final last = state.answers.isEmpty ? '' : state.answers.last;
      state = state.copyWith(
        clearError: true,
        questionTick: state.questionTick + 1,
      );
      if (state.isLastQuestion && last.isNotEmpty) {
        await submitAnswer(last);
      }
    }
  }

  /// Header X / completion close. Keeps the pending question (bubble returns)
  /// unless the evolution finished, in which case everything resets.
  void dismiss() {
    _answerGeneration++;
    if (VasCapability.isSupported()) {
      ref.read(ttsAudioServiceProvider.notifier).stopSpeaking();
    }
    switch (state.phase) {
      case EvolutionPhase.complete:
        unawaited(_store.clear());
        state = const EvolutionState();
      case EvolutionPhase.loading:
      case EvolutionPhase.answering:
      case EvolutionPhase.submitting:
        state = EvolutionState(
          phase: EvolutionPhase.ready,
          pendingQuestionId: state.pendingQuestionId,
          evolutionLevel: state.evolutionLevel,
        );
      case EvolutionPhase.idle:
      case EvolutionPhase.ready:
      case EvolutionPhase.submitted:
        // "Not now" / header X on the failure card counts as seen.
        _acknowledgeFailure();
        state = state.copyWith(
          conversationOpen: false,
          clearError: true,
          clearLastPlayerAnswer: true,
          pendingCheck: false,
          clearFailureNotice: true,
        );
    }
  }
}
