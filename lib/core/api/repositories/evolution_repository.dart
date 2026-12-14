import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/models/api/evolution_payloads.dart';

final _log = Logger('EvolutionRepository');

/// Immediate HTTP response from the async evolution answer endpoint.
class EvolutionAnswerResponse {
  const EvolutionAnswerResponse({
    required this.success,
    required this.message,
    required this.questionId,
  });

  final bool success;
  final String message;
  final int? questionId;
}

/// Contract so the notifier can be unit-tested with a fake.
abstract class EvolutionRepositoryContract {
  Future<EvolutionQuestionPayload> getQuestion();

  Future<EvolutionAnswerResponse> submitAnswers({
    required int questionId,
    required List<String> answers,
  });
}

/// Django evolution REST (`/api/game/evolution/*`, JWT).
class EvolutionRepository extends BaseRepository
    implements EvolutionRepositoryContract {
  EvolutionRepository({required ApiClient apiClient}) : super(apiClient);

  @override
  Future<EvolutionQuestionPayload> getQuestion() async {
    _log.info('GET evolution question');
    final response = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.evolutionQuestion,
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return EvolutionQuestionPayload.fromJson(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  @override
  Future<EvolutionAnswerResponse> submitAnswers({
    required int questionId,
    required List<String> answers,
  }) async {
    _log.info('POST evolution answer question=$questionId n=${answers.length}');
    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.evolutionAnswer,
      data: {'question_id': questionId, 'answers': answers},
      fromJson: (json) => json,
    );
    switch (response) {
      case ApiSuccess(:final data):
        final rawId = data['question_id'];
        return EvolutionAnswerResponse(
          success: data['success'] as bool? ?? true,
          message:
              data['message'] as String? ?? data['detail'] as String? ?? 'OK',
          questionId: rawId is int ? rawId : int.tryParse('$rawId'),
        );
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final evolutionRepositoryProvider = Provider<EvolutionRepositoryContract>((
  ref,
) {
  return EvolutionRepository(apiClient: ref.read(apiClientProvider));
});
