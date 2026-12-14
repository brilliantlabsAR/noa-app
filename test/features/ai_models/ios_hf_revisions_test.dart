import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/ios_apple_assets.dart';
import 'package:noa/features/ai_models/models/ios_hf_revisions.dart';
import 'package:noa/features/ai_models/models/model_id.dart';

void main() {
  // Models whose pin moves on iOS 27 (Core AI per-chip engines). Whisper
  // has one pin for every iOS.
  const coreAiIds = {ModelId.vlm, ModelId.textEmbedding};

  tearDown(() {
    IosHfRevisions.iosMajor = 0;
    IosAppleAssets.iosMajor = 0;
  });

  test(
    'iOS HF revisions are full commits (AppleSDK ModelRevisions.json pins)',
    () {
      final commit = RegExp(r'^[0-9a-f]{40}$');
      for (final id in ModelId.values) {
        if (id == ModelId.tts) {
          continue;
        }
        expect(IosHfRevisions.forId(id), matches(commit), reason: '$id');
      }
      // The voice is pinned per language in TtsEngine.
      expect(IosHfRevisions.forId(ModelId.tts), isEmpty);
      expect(
        IosHfRevisions.forId(ModelId.whisper),
        '9ba6f9d23242ef3f53275a6dd6d3192223ea0628',
      );
    },
  );

  test('below iOS 27 every model keeps its base pin', () {
    IosHfRevisions.iosMajor = 26;
    expect(
      IosHfRevisions.forId(ModelId.whisper),
      '9ba6f9d23242ef3f53275a6dd6d3192223ea0628',
    );
    expect(
      IosHfRevisions.forId(ModelId.vlm),
      'a7b31970466b3afed4ef3e40645f11c315dfd939',
    );
  });

  test('iOS 27+ moves only the Core AI models', () {
    final base = {
      for (final id in ModelId.values) id: IosHfRevisions.forId(id),
    };
    for (final major in [27, 28]) {
      IosHfRevisions.iosMajor = major;
      for (final id in ModelId.values) {
        if (id == ModelId.tts) {
          continue;
        }
        final pin = IosHfRevisions.forId(id);
        expect(pin, matches(r'^[0-9a-f]{40}$'), reason: '$id');
        if (coreAiIds.contains(id)) {
          expect(pin, isNot(base[id]), reason: '$id on iOS $major');
        } else {
          expect(pin, base[id], reason: '$id on iOS $major');
        }
      }
    }
    IosHfRevisions.iosMajor = 27;
    expect(
      IosHfRevisions.forId(ModelId.whisper),
      '9ba6f9d23242ef3f53275a6dd6d3192223ea0628',
    );
  });

  test('iOS 26 base pins still match their Apple packs', () {
    IosHfRevisions.iosMajor = 26;
    IosAppleAssets.iosMajor = 26;
    for (final entry in {
      ModelId.whisper: 'whisper',
      ModelId.vlm: 'lfm-vl',
      ModelId.textEmbedding: 'embedding-gemma',
    }.entries) {
      expect(
        IosAppleAssets.locationFor(
          entry.value,
          IosHfRevisions.forId(entry.key),
        ),
        isNotNull,
        reason: entry.value,
      );
    }
  });

  test('GLiNEREL pin matches its Apple pack, under its own pack ID', () {
    IosHfRevisions.iosMajor = 26;
    IosAppleAssets.iosMajor = 26;
    final location = IosAppleAssets.locationFor(
      'glinerel',
      IosHfRevisions.forId(ModelId.glinerel),
    );
    expect(location, isNotNull);
    expect(location!['packID'], 'glinerel-on-demand');
    expect(
      location['path'],
      'models/glinerel-on-demand/a9e63d69c66f739cc0f2fbc0827407e9b26a0280/engines.zip',
    );
    expect(location['ownsPack'], isTrue);
  });

  test('parses the iOS version string', () {
    expect(IosHfRevisions.parseIosMajor('Version 27.0 (Build 27A266)'), 27);
    expect(IosHfRevisions.parseIosMajor('Version 26.4.1 (Build 23E)'), 26);
    expect(IosHfRevisions.parseIosMajor(''), 0);
  });
}
