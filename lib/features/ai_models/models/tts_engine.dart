import 'package:flutter/foundation.dart';
import 'package:noa/core/utils/user_prefs.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';

/// On-device voice model families.
enum TtsFamily { phonon, pocket }

/// The on-device voice model for one language, on iOS and Android.
///
/// Phonon (English) and Pocket TTS (one model per language) are
/// flow-matching models: no separate codec, and voices are presets in the
/// model bundle.
///
/// Each model has its own SDK model name: the SDK binds a name to the repo
/// it was installed from. [revision] is the AppleSDK `ModelRevisions.json`
/// pin and is passed on iOS only; Android passes no revision, so the
/// AndroidSDK uses its own pin for the same repo.
class TtsEngine {
  const TtsEngine({
    required this.family,
    required this.repo,
    required this.modelType,
    required this.modelName,
    required this.revision,
    required this.voiceId,
  });

  final TtsFamily family;
  final String repo;
  final String modelType;
  final String modelName;
  final String revision;
  final String voiceId;

  /// Part of the model prefetch stamp on iOS instead of the TTS name and
  /// pin, which change with the language. Bump when this table changes.
  static const String tableStamp = 'ios-tts-phonon-pocket-2026-10-25';

  /// The one voice Noa speaks with, in every language.
  static const String voice = 'azelma';

  static const TtsEngine phonon = TtsEngine(
    family: TtsFamily.phonon,
    repo: 'TheStageAI/phonon-31m-en',
    modelType: 'phonon',
    modelName: 'tts_phonon_en',
    revision: '40147f523951130ecbd2808e51345e1b002248e5',
    voiceId: voice,
  );

  /// Pocket TTS 100M for [code], in the same [voice] as English (the SDK
  /// offers the English voice presets on every pack, next to its native one).
  static TtsEngine _pocket(String code, String revision) {
    return TtsEngine(
      family: TtsFamily.pocket,
      repo: 'TheStageAI/pocket-tts-100m-$code',
      modelType: 'pocket-tts',
      modelName: 'tts_pocket_$code',
      revision: revision,
      voiceId: voice,
    );
  }

  static TtsEngine forLanguage(VoiceLanguage language) {
    return switch (language) {
      VoiceLanguage.english => phonon,
      // Official Kyutai packs.
      VoiceLanguage.french => _pocket(
        'fr',
        'cce90903df69c457de1dc1a305167c6602a8958b',
      ),
      VoiceLanguage.german => _pocket(
        'de',
        'ef205a7e3e378b69cbf7b5dddf9f59381a9fdbd2',
      ),
      VoiceLanguage.italian => _pocket(
        'it',
        '1ce7d58aab8800983516488e0b32ae7e9424b56e',
      ),
      VoiceLanguage.spanish => _pocket(
        'es',
        '4114cf1f5388868ec682feb926711a32d80de9ba',
      ),
      VoiceLanguage.portuguese => _pocket(
        'pt',
        '6b842529893a651470d4969c22735228461aee20',
      ),
      VoiceLanguage.dutch => _pocket(
        'nl',
        '0c520f515718d3eb4e42fff13034d583ffa8816a',
      ),
      // Community packs.
      VoiceLanguage.japanese => _pocket(
        'ja',
        '2a1091976c856ad3a5e5b388ae749e17a05ce07d',
      ),
      VoiceLanguage.chinese => _pocket(
        'zh',
        '708aa9999a0308a7358c782f3afdbbce4354f80d',
      ),
      VoiceLanguage.korean => _pocket(
        'ko',
        '3f62d7d82ff3420aeb86cdfd9d0eb29dab686630',
      ),
      VoiceLanguage.hindi => _pocket(
        'hi',
        '7276475f49038781d0b99c7cbf57fb89756eb9d9',
      ),
      VoiceLanguage.polish => _pocket(
        'pl',
        'd54dc53acc417dd3ef2153e519c5a32fc94b82b3',
      ),
      VoiceLanguage.turkish => _pocket(
        'tr',
        'faffea53ef38c9328e32ceac0681386f440c12e8',
      ),
      VoiceLanguage.greek => _pocket(
        'el',
        '300fca915844c7202b859e46a4f1633875d444ae',
      ),
      VoiceLanguage.russian => _pocket(
        'ru',
        '02ba8a2eaf273b8dcdb44186aed07f00637b0751',
      ),
    };
  }

  /// Saved language token used instead of [UserPrefs] (tests have no
  /// storage).
  @visibleForTesting
  static String? savedLanguageOverride;

  /// The language picked in Settings, or English when this build does not
  /// offer it.
  static VoiceLanguage get currentLanguage => VoiceLanguage.fromSaved(
    savedLanguageOverride ?? UserPrefs().onDeviceTtsLanguage,
  );

  /// Engine for the language picked in Settings.
  static TtsEngine get current => forLanguage(currentLanguage);
}
