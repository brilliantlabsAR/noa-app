import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/program_cloud_audio.dart';
import 'package:noa/features/programs/constants/guided_ui_strings.dart';

/// Pure MiniApp cloud STT/TTS fallback rules (no I/O).
abstract final class MiniappCloudAudioFallback {
  MiniappCloudAudioFallback._();

  static const String providerLocal = 'local';
  static const String providerCloud = 'cloud';

  static bool exceedsSttLimit(int byteLength) {
    return byteLength > CloudSttTooLargeException.maxBytes;
  }

  /// Cloud only when local cannot complete. No input / overlay / call stay local skips.
  static bool shouldUseCloud({
    required bool hasInput,
    required bool blocked,
    required bool onDeviceSupported,
    required bool modelReady,
    required bool localCompletedOk,
    required bool localFailed,
  }) {
    if (!hasInput || blocked) {
      return false;
    }
    if (localCompletedOk) {
      return false;
    }
    if (!onDeviceSupported || !modelReady || localFailed) {
      return true;
    }
    return false;
  }

  static String resolveLanguage({
    String? nodeLanguage,
    required String whisperCode,
  }) {
    final node = nodeLanguage?.trim() ?? '';
    if (node.isNotEmpty) {
      return node;
    }
    return whisperCode.trim();
  }

  static Map<String, dynamic> sttSuccess({
    required String text,
    required String provider,
  }) {
    return {'status': 'success', 'text': text, 'provider': provider};
  }

  static Map<String, dynamic> ttsSuccess({
    required String text,
    required String provider,
  }) {
    return {'status': 'success', 'text': text, 'provider': provider};
  }

  static String errorMessage(Object error) {
    if (error is CloudSttTooLargeException) {
      return GuidedUiStrings.cloudSpeechAudioTooLarge;
    }
    if (error is ApiException) {
      if (error.statusCode == 402) {
        return GuidedUiStrings.cloudSpeechQuotaDenied;
      }
      final message = error.message.trim();
      if (message.isNotEmpty) {
        return message;
      }
    }
    return GuidedUiStrings.cloudSpeechFailed;
  }
}
