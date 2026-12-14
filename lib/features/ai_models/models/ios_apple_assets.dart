/// Apple-hosted asset packs for iOS model starts below iOS 27.
///
/// AppleSDK 27bf355 reads no bundled catalog; Apple delivery is used only when
/// a start passes `config['apple_asset']`. Below iOS 27 Noa passes the packs
/// uploaded for build 74+ (pack ID = model type, `bundles/<sha>/engines.zip`),
/// so the SDK tries Apple first and falls back to Hugging Face on its own.
/// iOS 27+ runs `engineSource = 'hf'` and gets no location.
///
/// Each pack was built from the HF commit listed here; a start with any other
/// revision gets no location (Apple bytes must match the requested revision).
abstract final class IosAppleAssets {
  IosAppleAssets._();

  /// iOS major version, set once before the first model start. 0 = unknown.
  static int iosMajor = 0;

  /// The SDK uses Apple delivery from iOS 26.4; it goes to HF on its own
  /// below that.
  static const int _firstAppleMajor = 26;
  static const int _firstHfOnlyMajor = 27;

  /// Model type → (HF revision the pack was built from, path in the pack).
  static const Map<String, (String, String)> _packs = {
    'silero-vad': (
      '35ed96c476de7653fa36bb8e79bcfcb687e9d0fe',
      'bundles/312d0b47ded8333c4c4144dac6928864804773f157c195f73599c1d25f5d6ab3/engines.zip',
    ),
    'wake-word': (
      '9b555f993fc67753f5ef283a5a08de1674cfffbb',
      'bundles/8eeb61b5eb4a2ecb6cba655b860f1e7db230bd5617daede1e01a2c9220eb4ea9/engines.zip',
    ),
    'speaker-id': (
      '75897a92ceec3594d9227aac2615151d5b4e4540',
      'bundles/abff633907ee771440b328101aa033e83cbe7c926f7dfef1fe13d938ffb864de/engines.zip',
    ),
    'smart-turn': (
      '48b78f261eca7e0a97a9219abf4d6abb7438e42a',
      'bundles/31e70d9d93fbf7f16ee6eea147cbbbe2ec6025177dc635ddef8aac463ea2473b/engines.zip',
    ),
    // TheWhisper v3, a new version of the whisper pack built by the SDK's
    // model_assets.py (models/<packID>/<revision>/ layout, standard engine).
    'whisper': (
      '9ba6f9d23242ef3f53275a6dd6d3192223ea0628',
      'models/whisper/9ba6f9d23242ef3f53275a6dd6d3192223ea0628/engines.zip',
    ),
    // English voice, essential at first install. Built by the SDK's
    // model_assets.py (models/<packID>/<revision>/ layout). Pocket TTS has
    // no pack: other languages come from HF.
    'phonon': (
      '40147f523951130ecbd2808e51345e1b002248e5',
      'models/phonon/40147f523951130ecbd2808e51345e1b002248e5/engines.zip',
    ),
    'nemotron-diarization': (
      '93f1ab02a9dd67c1bcdd7562572409948f453bb8',
      'bundles/b44340d8955755000caab93f39deb4f282000a2dc64b811310251e7664ab6aa2/engines.zip',
    ),
    // a7b31970 (speculative decoding) uploaded as a new version of the
    // same lfm-vl pack, on demand. Packs built by the SDK's model_assets.py
    // use the models/<packID>/<revision>/ layout, not bundles/<sha>/.
    'lfm-vl': (
      'a7b31970466b3afed4ef3e40645f11c315dfd939',
      'models/lfm-vl/a7b31970466b3afed4ef3e40645f11c315dfd939/engines.zip',
    ),
    'mobile-clip-image': (
      '4473ae039b895d1f14cb88e266e9a862fbb7c5c8',
      'bundles/624a71c21bcaa4c4a72e1d15f0bb1b3592759c0c40fc83b06df998d104f4cde4/engines.zip',
    ),
    'embedding-gemma': (
      '7e9009f1320253214d870cf6d56a2a7783df1205',
      'bundles/0da15c3528927bdb43c8fab9e9b5f96a1fa3370c5b813aa3778bf1b992f245da/engines.zip',
    ),
    // GLiNEREL memory tags, on demand. Built by the SDK's model_assets.py
    // under its own pack ID (see [_packIds]).
    'glinerel': (
      'a9e63d69c66f739cc0f2fbc0827407e9b26a0280',
      'models/glinerel-on-demand/a9e63d69c66f739cc0f2fbc0827407e9b26a0280/engines.zip',
    ),
  };

  /// Packs uploaded under an ID other than their model type.
  static const Map<String, String> _packIds = {
    'glinerel': 'glinerel-on-demand',
  };

  /// Packs another slot still reads after the first install (the notes VAD
  /// starts a second Silero slot from the same engines), so the SDK must not
  /// remove them after preparation.
  static const Set<String> _sharedPacks = {'silero-vad'};

  /// The `apple_asset` value for this start, or null to use HF only.
  static Map<String, dynamic>? locationFor(String modelType, String revision) {
    if (iosMajor < _firstAppleMajor || iosMajor >= _firstHfOnlyMajor) {
      return null;
    }
    final pack = _packs[modelType];
    if (pack == null || pack.$1 != revision) {
      return null;
    }
    return {
      'packID': _packIds[modelType] ?? modelType,
      'path': pack.$2,
      'ownsPack': !_sharedPacks.contains(modelType),
    };
  }

  /// [config] plus `apple_asset` when this start has a pack.
  static Map<String, dynamic>? withLocation(
    Map<String, dynamic>? config, {
    required String modelType,
    required String revision,
  }) {
    final location = locationFor(modelType, revision);
    if (location == null) {
      return config;
    }
    return {...?config, 'apple_asset': location};
  }
}
