import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/ios_apple_assets.dart';
import 'package:noa/features/ai_models/models/ios_hf_revisions.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';

void main() {
  // iOS model types (VasPlatformModelSettings resolves these on iOS only).
  // The voice is per language (TtsEngine): tested on its own below.
  const iosTypes = <ModelId, String>{
    ModelId.vad: 'silero-vad',
    ModelId.wakeWord: 'wake-word',
    ModelId.smartTurn: 'smart-turn',
    ModelId.whisper: 'whisper',
    ModelId.speakerId: 'speaker-id',
    ModelId.nemotronDiarization: 'nemotron-diarization',
    ModelId.vlm: 'lfm-vl',
    ModelId.imageEmbedding: 'mobile-clip-image',
    ModelId.textEmbedding: 'embedding-gemma',
  };

  tearDown(() {
    IosAppleAssets.iosMajor = 0;
  });

  // Pins bumped without an Apple pack built from the new commit yet: these
  // download from Hugging Face on iOS 26 until the pack is uploaded. Remove
  // the entry with the upload (the second test fails as a reminder).
  const awaitingPack = <ModelId>{};

  test('iOS 26: every pinned model gets its Apple pack', () {
    IosAppleAssets.iosMajor = 26;
    for (final entry in iosTypes.entries) {
      if (awaitingPack.contains(entry.key)) {
        continue;
      }
      final location = IosAppleAssets.locationFor(
        entry.value,
        IosHfRevisions.forId(entry.key),
      );
      expect(location, isNotNull, reason: entry.value);
      expect(location!['packID'], entry.value);
      expect(
        location['path'],
        anyOf(
          matches(r'^bundles/[0-9a-f]{64}/engines\.zip$'),
          // SDK model_assets.py layout: models/<packID>/<revision>/engines.zip
          equals(
            'models/${entry.value}/${IosHfRevisions.forId(entry.key)}/engines.zip',
          ),
        ),
      );
    }
  });

  test('iOS 26: a pin awaiting its pack falls back to HF (no stale pack)', () {
    IosAppleAssets.iosMajor = 26;
    for (final id in awaitingPack) {
      expect(
        IosAppleAssets.locationFor(iosTypes[id]!, IosHfRevisions.forId(id)),
        isNull,
        reason: '$id has a pack now — drop it from awaitingPack',
      );
    }
  });

  test('iOS 26: Phonon (English voice) has its pack, Pocket TTS does not', () {
    IosAppleAssets.iosMajor = 26;
    final phonon = TtsEngine.forLanguage(VoiceLanguage.english);
    final location = IosAppleAssets.locationFor(
      phonon.modelType,
      phonon.revision,
    );
    expect(location, isNotNull);
    expect(location!['packID'], 'phonon');
    expect(location['path'], 'models/phonon/${phonon.revision}/engines.zip');
    final french = TtsEngine.forLanguage(VoiceLanguage.french);
    expect(
      IosAppleAssets.locationFor(french.modelType, french.revision),
      isNull,
    );
  });

  test('iOS 27+ and below 26 get no location (HF)', () {
    for (final major in [0, 17, 25, 27, 28]) {
      IosAppleAssets.iosMajor = major;
      expect(
        IosAppleAssets.locationFor(
          'whisper',
          IosHfRevisions.forId(ModelId.whisper),
        ),
        isNull,
        reason: 'iOS $major',
      );
    }
  });

  test('a revision the pack was not built from gets no location', () {
    IosAppleAssets.iosMajor = 26;
    expect(IosAppleAssets.locationFor('whisper', 'main'), isNull);
  });

  test('withLocation keeps existing keys and adds apple_asset', () {
    IosAppleAssets.iosMajor = 26;
    final config = IosAppleAssets.withLocation(
      {'keep': 1},
      modelType: 'silero-vad',
      revision: IosHfRevisions.forId(ModelId.vad),
    );
    expect(config!['keep'], 1);
    expect((config['apple_asset'] as Map)['ownsPack'], isFalse);
  });
}
