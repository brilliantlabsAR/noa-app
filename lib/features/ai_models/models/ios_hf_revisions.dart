import 'dart:io';

import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/features/ai_models/models/model_id.dart';

/// Full HF commits for iOS model starts.
///
/// Keep equal to the AppleSDK `ModelRevisions.json` of the SDK release in use
/// (an installed model is reused until `removeModel`; `QlipSdk.startModel`
/// removes a copy with an older revision before every start). Branch in the
/// comment is provenance only.
///
/// iOS 27+ uses the [_coreAi] pins: those commits add Core AI engines built
/// for the phone's chip, which the SDK fetches from HF on its own. Their
/// standard engines are byte-identical to the base pins, so below iOS 27 the
/// base pins stay: no re-download and the Apple packs in [IosAppleAssets]
/// still match. A phone that updates to iOS 27 gets the new pin, so the
/// stale-revision cleanup swaps its copy once. Whisper has one pin for every
/// iOS: its commit holds both the standard and the Core AI engines.
abstract final class IosHfRevisions {
  IosHfRevisions._();

  /// First iOS major on which the SDK loads Core AI engines.
  static const int coreAiMajor = 27;

  /// iOS major version; 0 off iOS or when it cannot be read. Read
  /// synchronously because [modelConfigs] captures revisions on first use.
  /// Tests set it directly.
  static int iosMajor = _readIosMajor();

  static String forId(ModelId id) {
    if (iosMajor >= coreAiMajor) {
      final coreAi = _coreAi[id];
      if (coreAi != null) {
        return coreAi;
      }
    }
    return _base(id);
  }

  /// Pins with Core AI per-chip engines (iOS 27+ only).
  static const Map<ModelId, String> _coreAi = {
    ModelId.vlm: 'fb694f104072e90a714999239cdcc37626fe179d',
    ModelId.textEmbedding: 'fe73eab44973f01e486ecc578b2b9bd92fc9f8bb',
  };

  static String _base(ModelId id) {
    return switch (id) {
      // main
      ModelId.vad => '35ed96c476de7653fa36bb8e79bcfcb687e9d0fe',
      // v3
      ModelId.wakeWord => '9b555f993fc67753f5ef283a5a08de1674cfffbb',
      // main
      ModelId.smartTurn => '48b78f261eca7e0a97a9219abf4d6abb7438e42a',
      // Per language: [TtsEngine] (Phonon / Pocket TTS).
      ModelId.tts => '',
      // develop — TheWhisper v3 (AppleSDK 4c58786): new checkpoint and
      // tokenizer; Core AI per-chip packs h16p-h19p, decoder compiled on the
      // device.
      ModelId.whisper => '9ba6f9d23242ef3f53275a6dd6d3192223ea0628',
      // main
      ModelId.speakerId => '75897a92ceec3594d9227aac2615151d5b4e4540',
      // main
      ModelId.nemotronDiarization => '93f1ab02a9dd67c1bcdd7562572409948f453bb8',
      // main — LFM2.5-VL with the speculative-decoding drafter (AppleSDK 3c0a4ec)
      ModelId.vlm => 'a7b31970466b3afed4ef3e40645f11c315dfd939',
      // main
      ModelId.imageEmbedding => '4473ae039b895d1f14cb88e266e9a862fbb7c5c8',
      // main
      ModelId.textEmbedding => '7e9009f1320253214d870cf6d56a2a7783df1205',
      // AppleSDK ModelRevisions.json (Core AI engines in the same commit).
      // Narrative stores any model_rev; new labels or decode options need a
      // new labels_version there first.
      ModelId.glinerel => ModelConstants.glinerelIosRevision,
    };
  }

  /// `Platform.operatingSystemVersion` on iOS reads "Version 27.0 (Build …)".
  static int _readIosMajor() {
    if (!Platform.isIOS) {
      return 0;
    }
    return parseIosMajor(Platform.operatingSystemVersion);
  }

  /// Major version from an iOS version string; 0 when there is none.
  static int parseIosMajor(String version) {
    final match = RegExp(r'(\d+)\.').firstMatch(version);
    if (match == null) {
      return 0;
    }
    return int.tryParse(match.group(1)!) ?? 0;
  }
}
