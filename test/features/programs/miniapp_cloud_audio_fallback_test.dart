import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/program_cloud_audio.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';
import 'package:noa/features/programs/utils/miniapp_cloud_audio_fallback.dart';

void main() {
  group('MiniappCloudAudioFallback.exceedsSttLimit', () {
    test('is false at the 10 MiB limit and true above it', () {
      expect(
        MiniappCloudAudioFallback.exceedsSttLimit(
          CloudSttTooLargeException.maxBytes,
        ),
        isFalse,
      );
      expect(
        MiniappCloudAudioFallback.exceedsSttLimit(
          CloudSttTooLargeException.maxBytes + 1,
        ),
        isTrue,
      );
    });
  });

  group('MiniappCloudAudioFallback.shouldUseCloud', () {
    test('does not call cloud when local succeeded', () {
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: true,
          blocked: false,
          onDeviceSupported: true,
          modelReady: true,
          localCompletedOk: true,
          localFailed: false,
        ),
        isFalse,
      );
    });

    test('does not call cloud without input or when blocked', () {
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: false,
          blocked: false,
          onDeviceSupported: false,
          modelReady: false,
          localCompletedOk: false,
          localFailed: true,
        ),
        isFalse,
      );
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: true,
          blocked: true,
          onDeviceSupported: false,
          modelReady: false,
          localCompletedOk: false,
          localFailed: true,
        ),
        isFalse,
      );
    });

    test('uses cloud when unsupported, model not ready, or local failed', () {
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: true,
          blocked: false,
          onDeviceSupported: false,
          modelReady: false,
          localCompletedOk: false,
          localFailed: false,
        ),
        isTrue,
      );
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: true,
          blocked: false,
          onDeviceSupported: true,
          modelReady: false,
          localCompletedOk: false,
          localFailed: false,
        ),
        isTrue,
      );
      expect(
        MiniappCloudAudioFallback.shouldUseCloud(
          hasInput: true,
          blocked: false,
          onDeviceSupported: true,
          modelReady: true,
          localCompletedOk: false,
          localFailed: true,
        ),
        isTrue,
      );
    });
  });

  group('MiniappCloudAudioFallback mapping', () {
    test('resolveLanguage prefers node language', () {
      expect(
        MiniappCloudAudioFallback.resolveLanguage(
          nodeLanguage: 'fr-FR',
          whisperCode: 'en',
        ),
        'fr-FR',
      );
      expect(
        MiniappCloudAudioFallback.resolveLanguage(
          nodeLanguage: '  ',
          whisperCode: 'en',
        ),
        'en',
      );
    });

    test('stt JSON maps text for node result', () {
      final parsed = CloudSttResult.fromJson({
        'text': 'Hello, how are you?',
        'language': 'en',
        'durationMs': 1250,
        'provider': 'Soniox',
        'model': 'stt-async-v5',
      });
      expect(parsed.text, 'Hello, how are you?');
      final result = MiniappCloudAudioFallback.sttSuccess(
        text: parsed.text,
        provider: MiniappCloudAudioFallback.providerCloud,
      );
      expect(result['status'], 'success');
      expect(result['text'], 'Hello, how are you?');
      expect(result['provider'], 'cloud');
    });

    test('402 maps to quota message', () {
      expect(
        MiniappCloudAudioFallback.errorMessage(
          const ApiException(
            type: ApiExceptionType.forbidden,
            message: 'quota',
            statusCode: 402,
          ),
        ),
        GuidedUiStrings.cloudSpeechQuotaDenied,
      );
    });

    test('too-large audio maps without posting', () {
      expect(
        MiniappCloudAudioFallback.errorMessage(
          const CloudSttTooLargeException(11 * 1024 * 1024),
        ),
        GuidedUiStrings.cloudSpeechAudioTooLarge,
      );
    });

    test('TTS success shape and non-200 / generic errors', () {
      expect(
        MiniappCloudAudioFallback.ttsSuccess(
          text: 'Hello',
          provider: MiniappCloudAudioFallback.providerCloud,
        ),
        {'status': 'success', 'text': 'Hello', 'provider': 'cloud'},
      );
      expect(
        MiniappCloudAudioFallback.errorMessage(
          const ApiException(
            type: ApiExceptionType.server,
            message: 'Cloud TTS returned no audio',
            statusCode: 500,
          ),
        ),
        'Cloud TTS returned no audio',
      );
      expect(
        MiniappCloudAudioFallback.errorMessage(StateError('boom')),
        GuidedUiStrings.cloudSpeechFailed,
      );
    });
  });
}
