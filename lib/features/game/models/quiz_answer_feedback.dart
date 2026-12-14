/// What the answer buttons show after a tap (PvP quiz and NPC non-combat):
/// the pick, then the verdict.
class QuizAnswerFeedback {
  const QuizAnswerFeedback({
    required this.roundNumber,
    required this.selectedIndex,
    this.correctIndex,
  });

  final int roundNumber;
  final int selectedIndex;

  /// Null until the server has judged the answer.
  final int? correctIndex;

  bool get revealed => correctIndex != null;
}
