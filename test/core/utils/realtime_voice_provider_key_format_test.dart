import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/utils/realtime_voice_provider_key_format.dart';
import 'package:noa/models/api/livekit_token_response.dart';

void main() {
  group('classifyRealtimeVoiceProviderKey', () {
    test('recognizes OpenAI sk- prefix', () {
      expect(
        classifyRealtimeVoiceProviderKey('sk-test-key'),
        RealtimeVoiceProviderKeyKind.openAi,
      );
    });

    test('recognizes Gemini AIza prefix', () {
      expect(
        classifyRealtimeVoiceProviderKey(
          'AIzaSyABCDEFGHIJKLMNOPQRSTUVWXYZ0123456',
        ),
        RealtimeVoiceProviderKeyKind.gemini,
      );
    });

    test('recognizes the Gemini AQ. auth key', () {
      expect(
        classifyRealtimeVoiceProviderKey('AQ.Ab8RN6LfakeKey_abc-123.xyz789'),
        RealtimeVoiceProviderKeyKind.gemini,
      );
    });

    test('AQ needs the dot, the case and a real length', () {
      for (final key in [
        'aq.Ab8RN6LfakeKey_abc-123.xyz789',
        'AQAb8RN6LfakeKey_abc-123xyz789',
        'AQ.short',
      ]) {
        expect(
          classifyRealtimeVoiceProviderKey(key),
          RealtimeVoiceProviderKeyKind.invalid,
          reason: key,
        );
      }
    });

    test('empty string is empty kind', () {
      expect(
        classifyRealtimeVoiceProviderKey('  '),
        RealtimeVoiceProviderKeyKind.empty,
      );
    });

    test('unknown prefix is invalid', () {
      expect(
        classifyRealtimeVoiceProviderKey('bad-key'),
        RealtimeVoiceProviderKeyKind.invalid,
      );
    });
  });

  group('realtimeVoiceAssistantLabel', () {
    test('maps key kinds to assistant labels', () {
      expect(
        realtimeVoiceAssistantLabel(RealtimeVoiceProviderKeyKind.openAi),
        contains('NoaRealtimeOpenAI'),
      );
      expect(
        realtimeVoiceAssistantLabel(RealtimeVoiceProviderKeyKind.gemini),
        contains('NoaRealtimeGemini'),
      );
      expect(
        realtimeVoiceAssistantLabel(RealtimeVoiceProviderKeyKind.empty),
        'Noa Classic',
      );
      expect(
        realtimeVoiceAssistantLabel(
          RealtimeVoiceProviderKeyKind.empty,
          classicAgentFallback: 'NoaClassic2',
        ),
        'NoaClassic2',
      );
    });
  });

  group('realtimeVoiceKeyAbsentHint', () {
    test('mentions hosted Classic assistant when no key', () {
      expect(realtimeVoiceKeyAbsentHint(), contains('NoaClassic'));
    });
  });

  group('realtimeVoiceKeyClearedMessage', () {
    test('mentions Classic agent reconnect', () {
      expect(realtimeVoiceKeyClearedMessage(), contains('Noa Classic'));
    });
  });

  group('byokTokenErrorMessage', () {
    test('maps invalid_realtime_key to fallback when message is generic', () {
      final error = ApiException.validation(
        message: 'Request failed',
        statusCode: 400,
        errorCode: invalidRealtimeKeyErrorCode,
      );
      expect(
        byokTokenErrorMessage(error),
        contains('Invalid OpenAI or Gemini API key'),
      );
    });

    test('uses server message when present', () {
      final error = ApiException.validation(
        message: 'The openai API rejected the provided realtime key.',
        statusCode: 400,
        errorCode: invalidRealtimeKeyErrorCode,
      );
      expect(
        byokTokenErrorMessage(error),
        'The openai API rejected the provided realtime key.',
      );
    });
  });

  group('isInvalidByokRealtimeKeyError', () {
    test('detects ApiException with invalid_realtime_key', () {
      final error = ApiException.validation(
        message: 'rejected',
        statusCode: 400,
        errorCode: invalidRealtimeKeyErrorCode,
      );
      expect(isInvalidByokRealtimeKeyError(error), isTrue);
    });
  });

  group('LiveKitTokenResponse', () {
    test('parses BYOK OpenAI agent_name', () {
      final response = LiveKitTokenResponse.fromJson({
        'ok': true,
        'participant_token': 'token',
        'room_name': 'room',
        'participant_name': 'user',
        'agent_name': 'NoaRealtimeOpenAI',
        'server_url': 'wss://livekit.example',
      });

      expect(response.agentName, 'NoaRealtimeOpenAI');
    });
  });
}
