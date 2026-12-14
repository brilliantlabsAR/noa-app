import 'package:noa/models/api/evolution_payloads.dart';

/// Avatar evolution flow phases (see [EvolutionNotifier]).
enum EvolutionPhase {
  idle,
  ready,
  loading,
  answering,
  submitting,
  submitted,
  complete,
}

/// Immutable notifier state.
///
/// The conversation renders inside `UniversalInteractionOverlay` (same
/// white-question / blue-answer bubbles as Genesis) while [conversationOpen];
/// the "Evolve?" callout beside the avatar shows whenever [showsBadge].
class EvolutionState {
  const EvolutionState({
    this.phase = EvolutionPhase.idle,
    this.pendingQuestionId,
    this.evolutionLevel,
    this.question,
    this.answers = const [],
    this.currentIndex = 0,
    this.completion,
    this.error,
    this.conversationOpen = false,
    this.lastPlayerAnswer,
    this.pendingCheck = false,
    this.questionTick = 0,
    this.submittedStale = false,
    this.failureNotice,
  });

  final EvolutionPhase phase;
  final int? pendingQuestionId;
  final int? evolutionLevel;
  final EvolutionQuestionPayload? question;
  final List<String> answers;
  final int currentIndex;
  final EvolutionCompletePayload? completion;
  final String? error;

  /// Overlay conversation is on screen (bubble tapped / push tapped).
  final bool conversationOpen;

  /// Player's blue bubble during the windup before the next question.
  final String? lastPlayerAnswer;

  /// Windup / POST in flight → thinking dots, input hidden.
  final bool pendingCheck;

  /// Bumps whenever a new question line is presented (typewriter key).
  final int questionTick;

  /// Submitted long ago and the server still reports processing: the callout
  /// asks the user to tap to check instead of a plain "Evolving…".
  final bool submittedStale;

  /// The last evolution failed server-side (phase is [EvolutionPhase.ready]
  /// again). Drives the "Evolution failed" callout; its tap shows this reason
  /// and a "try again?" card. Cleared by either choice.
  final String? failureNotice;

  bool get showsFailure =>
      phase == EvolutionPhase.ready && failureNotice != null;

  bool get showsBadge {
    return !conversationOpen &&
        (phase == EvolutionPhase.ready ||
            phase == EvolutionPhase.submitted ||
            phase == EvolutionPhase.complete);
  }

  /// Drives [ActiveOverlayKind.evolution], shell lock and the overlay branch.
  bool get isConversationActive => conversationOpen;

  String? get currentQuestion {
    final questions = question?.questions;
    if (questions == null ||
        currentIndex < 0 ||
        currentIndex >= questions.length) {
      return null;
    }
    return questions[currentIndex];
  }

  bool get isLastQuestion {
    final count = question?.questions.length ?? 0;
    return count > 0 && currentIndex >= count - 1;
  }

  EvolutionState copyWith({
    EvolutionPhase? phase,
    int? pendingQuestionId,
    int? evolutionLevel,
    EvolutionQuestionPayload? question,
    List<String>? answers,
    int? currentIndex,
    EvolutionCompletePayload? completion,
    String? error,
    bool clearError = false,
    bool clearQuestion = false,
    bool? conversationOpen,
    String? lastPlayerAnswer,
    bool clearLastPlayerAnswer = false,
    bool? pendingCheck,
    int? questionTick,
    bool? submittedStale,
    String? failureNotice,
    bool clearFailureNotice = false,
  }) {
    return EvolutionState(
      phase: phase ?? this.phase,
      pendingQuestionId: pendingQuestionId ?? this.pendingQuestionId,
      evolutionLevel: evolutionLevel ?? this.evolutionLevel,
      question: clearQuestion ? null : (question ?? this.question),
      answers: answers ?? this.answers,
      currentIndex: currentIndex ?? this.currentIndex,
      completion: completion ?? this.completion,
      error: clearError ? null : (error ?? this.error),
      conversationOpen: conversationOpen ?? this.conversationOpen,
      lastPlayerAnswer: clearLastPlayerAnswer
          ? null
          : (lastPlayerAnswer ?? this.lastPlayerAnswer),
      pendingCheck: pendingCheck ?? this.pendingCheck,
      questionTick: questionTick ?? this.questionTick,
      submittedStale: submittedStale ?? this.submittedStale,
      failureNotice: clearFailureNotice
          ? null
          : (failureNotice ?? this.failureNotice),
    );
  }
}
