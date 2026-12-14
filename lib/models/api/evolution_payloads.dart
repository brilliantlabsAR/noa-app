/// `GET /api/game/evolution/question/` response.
class EvolutionQuestionPayload {
  const EvolutionQuestionPayload({
    required this.questionId,
    required this.evolutionLevel,
    required this.questions,
    this.createdAt,
  });

  final int questionId;
  final int evolutionLevel;
  final List<String> questions;
  final String? createdAt;

  static EvolutionQuestionPayload fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    final questions = <String>[];
    if (rawQuestions is List) {
      for (final q in rawQuestions) {
        final text = _questionText(q);
        if (text.isNotEmpty) {
          questions.add(text);
        }
      }
    }
    return EvolutionQuestionPayload(
      questionId: _asInt(json['question_id']) ?? 0,
      evolutionLevel: _asInt(json['evolution_level']) ?? 0,
      questions: questions,
      createdAt: json['created_at']?.toString(),
    );
  }

  /// Backend may send plain strings or `{question|text|prompt: ...}` objects.
  static String _questionText(Object? q) {
    if (q is String) {
      return q.trim();
    }
    if (q is Map) {
      for (final key in const ['question', 'text', 'prompt']) {
        final v = q[key];
        if (v is String && v.trim().isNotEmpty) {
          return v.trim();
        }
      }
    }
    return '';
  }
}

/// `evolution_complete` push / WS `data` payload.
class EvolutionCompletePayload {
  const EvolutionCompletePayload({
    required this.evolutionLevel,
    required this.questionId,
    this.evolutionType,
    this.evolutionCategory,
    this.avatarVersion,
    this.enhancementPhrase,
    this.title,
    this.body,
  });

  final int evolutionLevel;
  final int questionId;
  final String? evolutionType;
  final String? evolutionCategory;
  final int? avatarVersion;
  final String? enhancementPhrase;
  final String? title;
  final String? body;

  static EvolutionCompletePayload fromFlat(
    Map<String, dynamic> flat, {
    String? title,
    String? body,
  }) {
    return EvolutionCompletePayload(
      evolutionLevel: _asInt(flat['evolution_level']) ?? 0,
      questionId: _asInt(flat['question_id']) ?? 0,
      evolutionType: flat['evolution_type']?.toString(),
      evolutionCategory: flat['evolution_category']?.toString(),
      avatarVersion: _asInt(flat['avatar_version']),
      enhancementPhrase: flat['enhancement_phrase']?.toString(),
      title: title,
      body: body,
    );
  }
}

int? _asInt(Object? v) {
  if (v is int) {
    return v;
  }
  if (v is num) {
    return v.toInt();
  }
  if (v is String) {
    return int.tryParse(v.trim());
  }
  return null;
}
