import 'package:noa/models/game/pvp_answer_clock.dart';

/// One player's view of a PvP quiz match (game-service `quiz` block).
///
/// `GET /api/game/pvp/challenge/{id}/` nests it under `quiz` (absent for a
/// free-text match); `POST .../pvp/challenge/answer/` returns the same fields
/// at the top level. Nothing about the opponent's picks arrives before the
/// match is over, so only the viewer's own next question is here.
class PvpQuizState {
  const PvpQuizState({
    required this.currentRound,
    required this.prompt,
    required this.options,
    required this.winsMe,
    required this.winsOpponent,
    this.outcome,
    this.clock,
    this.myAnswers = const [],
  });

  /// The viewer's own next round; null when they have answered everything.
  final int? currentRound;
  final String? prompt;

  /// Answers exactly as served — the answer is sent as an index into these.
  final List<String> options;
  final int winsMe;
  final int winsOpponent;

  /// Set once the match is decided.
  final PvpQuizOutcome? outcome;

  /// The 30 s answer window, when one is running (for either player).
  final PvpAnswerClock? clock;

  /// The viewer's own answers so far, with the right option once answered.
  final List<PvpQuizAnswer> myAnswers;

  PvpQuizAnswer? answerFor(int roundNumber) {
    for (final answer in myAnswers) {
      if (answer.roundNumber == roundNumber) {
        return answer;
      }
    }
    return null;
  }

  /// True while the viewer has a question to answer.
  bool get hasQuestion =>
      outcome == null && currentRound != null && options.isNotEmpty;

  /// The same match with [clock] swapped in.
  PvpQuizState withClock(PvpAnswerClock? clock) => PvpQuizState(
    currentRound: currentRound,
    prompt: prompt,
    options: options,
    winsMe: winsMe,
    winsOpponent: winsOpponent,
    outcome: outcome,
    clock: clock,
    myAnswers: myAnswers,
  );

  /// The `quiz` block of a challenge GET; null for a free-text match.
  static PvpQuizState? fromChallengeState(Map<String, dynamic> data) {
    final quiz = data['quiz'];
    if (quiz is! Map) {
      return null;
    }
    return fromJson(quiz.cast<String, dynamic>());
  }

  /// The quiz fields themselves (`format: quiz`); null for anything else.
  static PvpQuizState? fromJson(Map<String, dynamic> json) {
    if (json['format'] != 'quiz') {
      return null;
    }
    final question = json['question'];
    final questionMap = question is Map
        ? question.cast<String, dynamic>()
        : const <String, dynamic>{};
    final rawOptions = questionMap['options'];
    final wins = json['wins'];
    final winsMap = wins is Map
        ? wins.cast<String, dynamic>()
        : const <String, dynamic>{};
    final outcome = json['outcome'];
    final rawAnswers = json['my_answers'];
    return PvpQuizState(
      currentRound: _int(json['current_round']),
      prompt: (questionMap['prompt'] as String?)?.trim(),
      options: rawOptions is List
          ? rawOptions.map((o) => '$o').toList(growable: false)
          : const [],
      winsMe: _int(winsMap['me']) ?? 0,
      winsOpponent: _int(winsMap['opponent']) ?? 0,
      outcome: outcome is Map
          ? PvpQuizOutcome.fromJson(outcome.cast<String, dynamic>())
          : null,
      clock: PvpAnswerClock.fromMap(json),
      myAnswers: rawAnswers is List
          ? [
              for (final a in rawAnswers)
                if (a is Map) PvpQuizAnswer.fromJson(a.cast<String, dynamic>()),
            ]
          : const [],
    );
  }

  static int? _int(Object? raw) {
    if (raw is int) {
      return raw;
    }
    if (raw is num) {
      return raw.toInt();
    }
    if (raw is String) {
      return int.tryParse(raw);
    }
    return null;
  }
}

/// How a decided quiz match ended, from the viewer's side.
class PvpQuizOutcome {
  const PvpQuizOutcome({
    required this.draw,
    required this.youWon,
    this.decidedInRound,
    this.timedOut = false,
  });

  final bool draw;
  final bool youWon;

  /// Settled by the answer clock, not by the answers.
  final bool timedOut;

  /// Past the main rounds means sudden death decided it.
  final int? decidedInRound;

  factory PvpQuizOutcome.fromJson(Map<String, dynamic> json) {
    return PvpQuizOutcome(
      draw: json['draw'] == true,
      youWon: json['you_won'] == true,
      decidedInRound: PvpQuizState._int(json['decided_in_round']),
      timedOut: json['timed_out'] == true,
    );
  }
}

/// One of the viewer's answers (`my_answers[]`). `correctIndex` arrives only
/// for a round already answered, so it can be shown without giving the
/// answer away first.
class PvpQuizAnswer {
  const PvpQuizAnswer({
    required this.roundNumber,
    required this.optionIndex,
    this.correct,
    this.correctIndex,
  });

  final int roundNumber;
  final int optionIndex;
  final bool? correct;
  final int? correctIndex;

  factory PvpQuizAnswer.fromJson(Map<String, dynamic> json) {
    return PvpQuizAnswer(
      roundNumber: PvpQuizState._int(json['round_number']) ?? 0,
      optionIndex: PvpQuizState._int(json['option_index']) ?? -1,
      correct: json['correct'] is bool ? json['correct'] as bool : null,
      correctIndex: PvpQuizState._int(json['correct_index']),
    );
  }
}
