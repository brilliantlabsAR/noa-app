import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:noa/services/noa_api.dart';

part 'livekit_token_response.freezed.dart';

/// Response from `POST /api/token/livekit/generate/`.
///
/// API keys: `ok`, `participant_token`, `room_name`, `participant_name`,
/// `agent_name`, `server_url`.
@freezed
sealed class LiveKitTokenResponse with _$LiveKitTokenResponse {
  const LiveKitTokenResponse._();

  const factory LiveKitTokenResponse({
    @Default(false) bool ok,
    @Default('') String participantToken,
    @Default('') String roomName,
    @Default('') String participantName,
    @Default('') String agentName,
    @Default('') String serverUrl,
    String? error,
  }) = _LiveKitTokenResponse;

  factory LiveKitTokenResponse.fromJson(Map<String, dynamic> json) {
    return LiveKitTokenResponse(
      ok: json['ok'] as bool? ?? false,
      participantToken: json['participant_token'] as String? ?? '',
      roomName: json['room_name'] as String? ?? '',
      participantName: json['participant_name'] as String? ?? '',
      agentName: json['agent_name'] as String? ?? '',
      serverUrl: json['server_url'] as String? ?? '',
      error: json['error'] as String?,
    );
  }

  ConnectionDetails toConnectionDetails() {
    return ConnectionDetails(
      serverUrl: serverUrl,
      roomName: roomName,
      participantName: participantName,
      participantToken: participantToken,
      agentName: agentName,
    );
  }
}
