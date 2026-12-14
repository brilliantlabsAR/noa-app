import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/utils/unknown_native_model_error.dart';

void main() {
  test('detects Qlip Unknown model errors', () {
    expect(
      isUnknownNativeModelError(
        Exception(
          'PlatformException(QLIP_SDK_ERROR, Unknown model: silero_vad, null, null)',
        ),
      ),
      isTrue,
    );
    expect(isUnknownNativeModelError(Exception('timeout')), isFalse);
  });

  test('maps native slot names for every on-device model', () {
    expect(
      modelIdFromUnknownNativeError(
        Exception('Unknown model: ${ModelConstants.vadModelName}'),
      ),
      ModelId.vad,
    );
    expect(
      modelIdFromUnknownNativeError(Exception('Unknown model: wake-word')),
      ModelId.wakeWord,
    );
    expect(
      modelIdFromUnknownNativeError(
        Exception('Unknown model: ${ModelConstants.smartTurnModelName}'),
      ),
      ModelId.smartTurn,
    );
    expect(
      modelIdFromUnknownNativeError(Exception('Unknown model: whisper')),
      ModelId.whisper,
    );
    expect(
      modelIdFromUnknownNativeError(
        Exception('Unknown model: ${ModelConstants.speakerIdModelName}'),
      ),
      ModelId.speakerId,
    );
    expect(
      modelIdFromUnknownNativeError(
        Exception(
          'Unknown model: ${ModelConstants.nemotronDiarizationModelName}',
        ),
      ),
      ModelId.nemotronDiarization,
    );
    expect(
      modelIdFromUnknownNativeError(Exception('Unknown model: vlm')),
      ModelId.vlm,
    );
    expect(
      modelIdFromUnknownNativeError(Exception('Unknown model: clip')),
      ModelId.imageEmbedding,
    );
    expect(
      modelIdFromUnknownNativeError(
        Exception('Unknown model: ${ModelConstants.gemmaEmbedModelName}'),
      ),
      ModelId.textEmbedding,
    );
    expect(
      modelIdFromUnknownNativeError(Exception('Unknown model: neutts.llm')),
      ModelId.tts,
    );
  });

  test('uses fallback id when the native name is unknown', () {
    expect(
      modelIdFromUnknownNativeError(
        Exception('Unknown model: not_a_real_slot'),
        fallbackId: ModelId.whisper,
      ),
      ModelId.whisper,
    );
  });

  test('scheduleUnknownNativeRecover is a no-op without a bound recoverer', () {
    bindUnknownNativeModelRecovery(null);
    scheduleUnknownNativeRecover(Exception('Unknown model: whisper'));
  });
}
