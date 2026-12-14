import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/game/models/pvp_quiz_state.dart';

/// Shapes from narrative `_quiz_state_for` (story_service.py).
Map<String, dynamic> _quiz({
  int? currentRound = 1,
  Map<String, dynamic>? outcome,
}) {
  return {
    'format': 'quiz',
    'current_round': currentRound,
    'total_rounds': 3,
    'sudden_death': false,
    'question': currentRound == null
        ? null
        : {
            'round_number': currentRound,
            'prompt': 'Which planet is largest?',
            'options': ['Mars', 'Jupiter', 'Venus', 'Earth'],
          },
    'my_answers': <Object>[],
    'opponent_answered': <Object>[],
    'wins': {'me': 2, 'opponent': 1},
    'needs_tiebreak': false,
    'outcome': outcome,
  };
}

void main() {
  group('PvpQuizState', () {
    test('GET without a quiz block is a free-text match', () {
      expect(PvpQuizState.fromChallengeState({'challenge': {}}), isNull);
    });

    test('GET quiz block gives this player their question', () {
      final quiz = PvpQuizState.fromChallengeState({'quiz': _quiz()})!;
      expect(quiz.currentRound, 1);
      expect(quiz.prompt, 'Which planet is largest?');
      expect(quiz.options, ['Mars', 'Jupiter', 'Venus', 'Earth']);
      expect(quiz.hasQuestion, isTrue);
    });

    test('answer response (flat fields) parses the same way', () {
      final quiz = PvpQuizState.fromJson({'success': true, ..._quiz()})!;
      expect(quiz.currentRound, 1);
    });

    test('all answered, not decided: no question (waiting)', () {
      final quiz = PvpQuizState.fromJson(_quiz(currentRound: null))!;
      expect(quiz.hasQuestion, isFalse);
      expect(quiz.outcome, isNull);
    });

    test('my_answers carry the verdict and the right option once answered', () {
      final json = _quiz(currentRound: 2);
      json['my_answers'] = [
        {
          'round_number': 1,
          'option_index': 0,
          'correct': false,
          'correct_index': 1,
        },
      ];
      final quiz = PvpQuizState.fromJson(json)!;
      final first = quiz.answerFor(1)!;
      expect(first.optionIndex, 0);
      expect(first.correct, isFalse);
      expect(first.correctIndex, 1);
      expect(quiz.answerFor(2), isNull);
    });

    test('decided match has an outcome and no question', () {
      final quiz = PvpQuizState.fromJson(
        _quiz(
          currentRound: null,
          outcome: {'draw': false, 'you_won': true, 'decided_in_round': 4},
        ),
      )!;
      expect(quiz.hasQuestion, isFalse);
      expect(quiz.outcome!.youWon, isTrue);
      expect(quiz.outcome!.decidedInRound, 4);
    });
  });

  group('answer options', () {
    test('PvP quiz question shows its options', () {
      final quiz = PvpQuizState.fromJson(_quiz())!;
      final state = EncounterState(isPvp: true, pvpQuiz: quiz);
      expect(state.answersByOptions, isTrue);
      expect(state.answerOptions, quiz.options);
    });

    // PvP is quiz-only (2026-10-11): the text input never shows in a match,
    // even before the quiz arrives or while waiting on the opponent.
    test('PvP without a quiz yet still takes no typed input', () {
      final state = EncounterState(isPvp: true);
      expect(state.answersByOptions, isTrue);
      expect(state.answerOptions, isEmpty);
    });

    test('waiting quiz player has no options and no typed input', () {
      final quiz = PvpQuizState.fromJson(_quiz(currentRound: null))!;
      final state = EncounterState(isPvp: true, pvpQuiz: quiz);
      expect(state.answersByOptions, isTrue);
      expect(state.answerOptions, isEmpty);
    });

    test('non-combat options unchanged', () {
      final state = EncounterState(
        isNonCombatPve: true,
        nonCombatOptions: ['A', 'B'],
      );
      expect(state.answerOptions, ['A', 'B']);
    });
  });
}
