import 'package:flutter_test/flutter_test.dart';
import 'package:noa/models/api/livekit_token_response.dart';

void main() {
  test('parses live token generate response with agent_name', () {
    final response = LiveKitTokenResponse.fromJson({
      'ok': true,
      'participant_token': 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.test',
      'room_name': 'd4e5f60718293a4b5c6d-room',
      'participant_name': 'player_one',
      'agent_name': 'NoaRealtimeOpenAI',
      'server_url': 'wss://livekit.example.com',
    });

    expect(response.ok, isTrue);
    expect(response.agentName, 'NoaRealtimeOpenAI');

    final details = response.toConnectionDetails();
    expect(details.agentName, 'NoaRealtimeOpenAI');
  });

  test('agent_name defaults to empty when absent', () {
    final response = LiveKitTokenResponse.fromJson({
      'ok': true,
      'participant_token': 'token',
      'room_name': 'room',
      'participant_name': 'user',
      'server_url': 'wss://example.com',
    });

    expect(response.agentName, '');
    expect(response.toConnectionDetails().agentName, '');
  });

  test('ok false when ok is false', () {
    final response = LiveKitTokenResponse.fromJson({
      'ok': false,
      'error': 'not allowed',
    });

    expect(response.ok, isFalse);
    expect(response.error, 'not allowed');
  });
}
