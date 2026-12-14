import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/play_ai_pack_settings.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';

void main() {
  setUp(() => TtsEngine.savedLanguageOverride = 'english');
  tearDown(() => TtsEngine.savedLanguageOverride = null);

  test('all voice and vision models map to v2 Play pack modules', () {
    expect(PlayAiPackSettings.releaseTag, 'sdk-0.3');
    expect(
      PlayAiPackSettings.packNameFor(ModelId.vad),
      'thestageai_models_vad',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.wakeWord),
      'thestageai_models_wake_word',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.smartTurn),
      'thestageai_models_smart_turn',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.speakerId),
      'thestageai_models_speaker_id',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.whisper),
      'thestageai_models_whisper',
    );
    // English (the default) speaks with Phonon from its pack.
    expect(
      PlayAiPackSettings.packNameFor(ModelId.tts),
      'thestageai_models_phonon',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.nemotronDiarization),
      'thestageai_models_nemotron_diarization',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.vlm),
      'thestageai_models_lfm_vl',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.imageEmbedding),
      'thestageai_models_mobile_clip',
    );
    expect(
      PlayAiPackSettings.packNameFor(ModelId.textEmbedding),
      'thestageai_models_embedding_gemma',
    );
  });

  test('release tags follow the AndroidSDK 0.6.0 pins', () {
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.tts),
      'phonon-31m-en-da8ec7f5',
    );
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.whisper),
      'whisper-1d59d418',
    );
    expect(PlayAiPackSettings.releaseTagFor(ModelId.vlm), 'lfm-vl-a75b7379');
    // 0.6.0 moved these from per-SoC builds to one hexrt bundle: new bytes,
    // so a new tag each.
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.wakeWord),
      'wake-word-f5e45a9a',
    );
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.nemotronDiarization),
      'nemotron-3a954c89',
    );
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.imageEmbedding),
      'mobile-clip-a976c173',
    );
    expect(
      PlayAiPackSettings.releaseTagFor(ModelId.textEmbedding),
      'embedding-gemma-4c6f7f76',
    );
    // Unchanged CPU packs keep the 0.3.0 tag, so they are not re-extracted.
    for (final id in [ModelId.vad, ModelId.smartTurn, ModelId.speakerId]) {
      expect(PlayAiPackSettings.releaseTagFor(id), 'sdk-0.3', reason: '$id');
    }
  });

  test('park grace matches Android SDK default', () {
    expect(PlayAiPackSettings.parkGraceMs, 45000);
  });

  test('Pocket TTS languages have no pack: Hugging Face only', () {
    TtsEngine.savedLanguageOverride = 'french';
    expect(PlayAiPackSettings.packNameFor(ModelId.tts), isNull);
    expect(
      PlayAiPackSettings.hfRepoFor(ModelId.tts),
      'TheStageAI/pocket-tts-100m-fr',
    );
  });
}
