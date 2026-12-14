import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/advice/models/advice_pending.dart';
import 'package:noa/features/advice/models/advice_summary.dart';

final _log = Logger('AdviceRepository');

/// Advice NPC routes under `/api/game/advice/` (answer straight away, 200).
class AdviceRepository extends BaseRepository {
  AdviceRepository({required ApiClient apiClient}) : super(apiClient);

  /// The ask waiting for the owner's OK, or null.
  Future<AdvicePending?> fetchPending() async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.advicePending,
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        return AdvicePending.fromJson(data['pending']);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Sends the ask out. [question] only when the owner edited it. Throws
  /// [ApiException] with the server's code and message on a refusal
  /// (`names_you`, `bad_question`, `content_not_allowed`, …).
  Future<void> approve({required String challengeId, String? question}) {
    _log.info('POST advice/approve $challengeId edited=${question != null}');
    return _post(ApiEndpoints.adviceApprove, {
      'challenge_id': challengeId,
      'question': ?question,
    });
  }

  Future<void> decline({required String challengeId}) {
    _log.info('POST advice/decline $challengeId');
    return _post(ApiEndpoints.adviceDecline, {'challenge_id': challengeId});
  }

  /// The newest summaries of advice on the player's own asks (also sent as
  /// `advice_summary` pushes), for reopening a missed one.
  Future<List<AdviceSummary>> fetchSummaries({int limit = 3}) async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.adviceSummaries,
      queryParameters: {'limit': limit},
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        final raw = data['summaries'];
        return [
          if (raw is List)
            for (final row in raw)
              if (row is Map) ?AdviceSummary.fromJson(row.cast()),
        ];
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// The owner opened the summary: the server tells the helpers.
  Future<void> markSummaryRead({required String challengeId}) {
    _log.info('POST advice/summaries/read $challengeId');
    return _post(ApiEndpoints.adviceSummaryRead, {'challenge_id': challengeId});
  }

  /// The owner thanks the helpers of [challengeId] (once; a second call is
  /// `already`). Throws [ApiException] on a refusal (`not_found`,
  /// `no_summary`, `disabled`).
  Future<void> thank({required String challengeId}) {
    _log.info('POST advice/summaries/thanks $challengeId');
    return _post(ApiEndpoints.adviceSummaryThanks, {
      'challenge_id': challengeId,
    });
  }

  Future<void> _post(String endpoint, Map<String, dynamic> body) async {
    final r = await apiClient.post<Map<String, dynamic>>(
      endpoint,
      data: body,
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        if (data['success'] == false) {
          throw ApiException(
            type: ApiExceptionType.validation,
            message: data['message']?.toString() ?? '',
            errorCode: data['code']?.toString(),
          );
        }
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final adviceRepositoryProvider = Provider<AdviceRepository>((ref) {
  return AdviceRepository(apiClient: ref.read(apiClientProvider));
});
