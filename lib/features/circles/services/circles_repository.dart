import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/circles/models/circle.dart';

final _log = Logger('CirclesRepository');

/// Circle routes under `/api/game/circles/`. A refusal throws
/// [ApiException] with `errorCode` `circle_<code>` (e.g.
/// `circle_already_replied`, `circle_content_refused`).
class CirclesRepository extends BaseRepository {
  CirclesRepository({required ApiClient apiClient}) : super(apiClient);

  /// The player's circle or invite. [markSeen] false for a badge read, so
  /// the `unread` counts stay.
  Future<CircleCurrent> current({bool markSeen = true}) async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.circlesCurrent,
      queryParameters: {'mark_seen': markSeen},
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        return CircleCurrent.fromJson(data);
      case ApiError(:final exception):
        // A server without circles (no route yet, or this build refused):
        // the player simply has none.
        if (exception.statusCode == 404 ||
            exception.errorCode == 'circle_new_app_only') {
          _log.info('circles unavailable here: ${exception.statusCode}');
          return const CircleCurrent();
        }
        throw exception;
    }
  }

  /// Accept the invite; answers like [current].
  Future<CircleCurrent> join(String circleId) async {
    _log.info('POST circle join $circleId');
    final data = await _post(ApiEndpoints.circleJoin(circleId), const {});
    return CircleCurrent.fromJson(data);
  }

  Future<void> decline(String circleId) async {
    _log.info('POST circle decline $circleId');
    await _post(ApiEndpoints.circleDecline(circleId), const {});
  }

  Future<void> leave(String circleId) async {
    _log.info('POST circle leave $circleId');
    await _post(ApiEndpoints.circleLeave(circleId), const {});
  }

  /// Keep going for another round (from the ending notice on).
  Future<void> keepGoing(String circleId) async {
    _log.info('POST circle continue $circleId');
    await _post(ApiEndpoints.circleContinue(circleId), const {});
  }

  /// The member's one reply to this week's question (1–500 chars).
  Future<void> reply({
    required String circleId,
    required String questionId,
    required String text,
  }) async {
    _log.info('POST circle reply $circleId');
    await _post(ApiEndpoints.circleReply(circleId), {
      'question_id': questionId,
      'text': text,
    });
  }

  /// Every story of the circle, newest first.
  Future<List<CircleStory>> stories(String circleId) async {
    final r = await apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.circleStories(circleId),
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        final raw = data['stories'];
        return [
          if (raw is List)
            for (final row in raw) ?CircleStory.fromJson(row),
        ];
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    final r = await apiClient.post<Map<String, dynamic>>(
      endpoint,
      data: body,
      fromJson: (json) => json,
    );
    switch (r) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

final circlesRepositoryProvider = Provider<CirclesRepository>((ref) {
  return CirclesRepository(apiClient: ref.read(apiClientProvider));
});
