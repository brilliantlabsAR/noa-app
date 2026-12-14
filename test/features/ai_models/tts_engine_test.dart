import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/models/tts_engine.dart';
import 'package:noa/features/ai_models/utils/unknown_native_model_error.dart';

final _commit = RegExp(r'^[0-9a-f]{40}$');

void main() {
  group('TtsEngine', () {
    test('English uses Phonon with the azelma voice', () {
      final engine = TtsEngine.forLanguage(VoiceLanguage.english);
      expect(engine.family, TtsFamily.phonon);
      expect(engine.repo, 'TheStageAI/phonon-31m-en');
      expect(engine.modelType, 'phonon');
      expect(engine.voiceId, 'azelma');
    });

    test('every other language uses a Pocket TTS model of its own', () {
      for (final lang in VoiceLanguage.values) {
        if (lang == VoiceLanguage.english) {
          continue;
        }
        final engine = TtsEngine.forLanguage(lang);
        expect(engine.family, TtsFamily.pocket, reason: lang.name);
        expect(engine.modelType, 'pocket-tts', reason: lang.name);
        expect(
          engine.repo,
          'TheStageAI/pocket-tts-100m-${lang.whisperCode}',
          reason: lang.name,
        );
        expect(engine.voiceId, 'azelma', reason: lang.name);
      }
    });

    test('no language uses NeuTTS', () {
      for (final lang in VoiceLanguage.values) {
        final engine = TtsEngine.forLanguage(lang);
        expect(engine.modelType, isNot(contains('neutts')), reason: lang.name);
      }
    });

    test('Phonon and Pocket models are pinned to exact commits', () {
      for (final lang in VoiceLanguage.values) {
        final engine = TtsEngine.forLanguage(lang);
        expect(engine.revision, matches(_commit), reason: lang.name);
      }
    });

    test('each voice model has its own SDK slot name', () {
      final names = VoiceLanguage.available
          .map((lang) => TtsEngine.forLanguage(lang).modelName)
          .toList();
      expect(names.toSet().length, names.length);
    });

    test('every slot name maps back to the TTS model in error recovery', () {
      for (final lang in VoiceLanguage.values) {
        final name = TtsEngine.forLanguage(lang).modelName;
        expect(modelIdFromNativeSlotName(name), ModelId.tts, reason: name);
      }
    });
  });

  group('VoiceLanguage', () {
    test('15 languages are offered, without Urdu', () {
      final all = VoiceLanguage.available;
      expect(all.length, 15);
      expect(all.map((l) => l.ttsToken), isNot(contains('urdu')));
    });

    test('saved values are unchanged for the existing languages', () {
      expect(VoiceLanguage.fromTtsToken('french'), VoiceLanguage.french);
      expect(VoiceLanguage.fromTtsToken('italian'), VoiceLanguage.italian);
      expect(VoiceLanguage.fromTtsToken('klingon'), isNull);
    });

    test('a saved language no longer offered falls back to English', () {
      expect(VoiceLanguage.fromSaved('urdu'), VoiceLanguage.english);
      expect(VoiceLanguage.fromSaved('french'), VoiceLanguage.french);
      expect(VoiceLanguage.fromSaved(null), VoiceLanguage.english);
    });
  });
}
