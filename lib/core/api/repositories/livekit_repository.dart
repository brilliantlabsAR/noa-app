import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/storage/realtime_api_key_store.dart';
import 'package:noa/models/api/livekit_token_response.dart';
import 'package:noa/services/noa_api.dart';

final _log = Logger('LiveKitRepository');

/// LiveKit room token issuance via REST API.
class LiveKitRepository extends BaseRepository {
  LiveKitRepository({
    required ApiClient apiClient,
    required RealtimeApiKeyStore realtimeApiKeyStore,
  }) : _realtimeApiKeyStore = realtimeApiKeyStore,
       super(apiClient);

  final RealtimeApiKeyStore _realtimeApiKeyStore;

  /// Request LiveKit connection details for the authenticated user.
  ///
  /// Sends optional [realtimeApiKey] when the user has a BYOK key saved locally.
  /// Omits the field entirely when no key is configured (NoaClassic dispatch).
  ///
  /// [inputMode] / [outputMode] are `"audio"` or `"text"` only. Omit both
  /// (null) to keep the backend default (audio). Never send `audio_webrtc`.
  Future<ConnectionDetails> generateConnectionDetails({
    String? inputMode,
    String? outputMode,
  }) async {
    _log.info('Requesting LiveKit token');

    final savedKey = await _realtimeApiKeyStore.read();
    final trimmed = savedKey?.trim();
    return _postTokenRequest(
      realtimeApiKey: trimmed != null && trimmed.isNotEmpty ? trimmed : null,
      inputMode: inputMode,
      outputMode: outputMode,
    );
  }

  /// Checks [realtimeApiKey] with the server before persisting it locally.
  ///
  /// Throws [ApiException] when the key is rejected (e.g. [invalidRealtimeKeyErrorCode]).
  Future<void> validateRealtimeVoiceKey(String realtimeApiKey) async {
    _log.info('Validating BYOK realtime voice key');
    await _postTokenRequest(realtimeApiKey: realtimeApiKey.trim());
  }

  Future<ConnectionDetails> _postTokenRequest({
    String? realtimeApiKey,
    String? inputMode,
    String? outputMode,
  }) async {
    // tz is seeded into the token's participant attributes so the agent knows
    // the user's timezone at join, without waiting for the post-connect
    // setAttributes update (which stays as the in-session refresh path).
    // inputMode / outputMode seed the same way — omit both for audio default.
    final body = <String, dynamic>{
      'tz': DateTime.now().timeZoneOffset.inMinutes,
      if (realtimeApiKey != null && realtimeApiKey.isNotEmpty)
        'realtimeApiKey': realtimeApiKey,
      if (inputMode != null) 'inputMode': inputMode,
      if (outputMode != null) 'outputMode': outputMode,
    };

    final response = await apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.livekitTokenGenerate,
      data: body,
      fromJson: (json) => json,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final parsed = LiveKitTokenResponse.fromJson(data);
        if (!parsed.ok) {
          throw Exception(parsed.error ?? 'LiveKit token request failed');
        }
        _log.info(
          'LiveKit token for room ${parsed.roomName} '
          'agent=${parsed.agentName}',
        );
        return parsed.toConnectionDetails();
      case ApiError(:final exception):
        _log.warning('LiveKit token request failed: ${exception.message}');
        throw exception;
    }
  }
}

final livekitRepositoryProvider = Provider<LiveKitRepository>((ref) {
  return LiveKitRepository(
    apiClient: ref.read(apiClientProvider),
    realtimeApiKeyStore: ref.read(realtimeApiKeyStoreProvider),
  );
});
