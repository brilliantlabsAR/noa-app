import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/services/vas_model_load_sequence.dart';

void main() {
  group('shouldPostStepUnloadLargeModel', () {
    test('never unloads on prefetch', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.whisper,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.prefetch,
        ),
        isFalse,
      );
    });

    test('skips unload when this model was disk-cached (warm Whisper)', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.whisper,
          wasDiskCachedAtPassStart: true,
          mode: VasModelLoadMode.connect,
        ),
        isFalse,
      );
    });

    test('unloads cold Whisper on session/connect (OOM before TTS)', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.whisper,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.session,
        ),
        isTrue,
      );
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.whisper,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.connect,
        ),
        isTrue,
      );
    });

    test('keeps TTS resident after connect cold compile', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.tts,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.connect,
        ),
        isFalse,
      );
    });

    test('keeps TTS resident after session cold compile too', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.tts,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.session,
        ),
        isFalse,
      );
    });

    test('does not unload lightweight models', () {
      expect(
        shouldPostStepUnloadLargeModel(
          id: ModelId.vad,
          wasDiskCachedAtPassStart: false,
          mode: VasModelLoadMode.connect,
        ),
        isFalse,
      );
    });
  });
}
