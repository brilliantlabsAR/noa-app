import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/voice_language.dart';
import 'package:noa/features/ai_models/providers/offered_voice_languages_provider.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

const _pixelNoBuild = ModelAvailabilityResult(
  availability: ModelAvailability.none,
  reason: 'not_published',
  variant: 'google_tensor_g5',
);

const _snapdragonNpu = ModelAvailabilityResult(
  availability: ModelAvailability.npu,
  reason: 'npu_bundle',
  variant: 'qualcomm_sm8650',
);

const _offline = ModelAvailabilityResult(
  availability: ModelAvailability.none,
  reason: 'network_unreachable',
  variant: 'google_tensor_g5',
);

void main() {
  test('a Pixel with no German voice build hides German', () {
    final offered = offeredVoiceLanguages({
      for (final l in VoiceLanguage.available) l: _pixelNoBuild,
    });

    expect(offered, [VoiceLanguage.english]);
  });

  test('a Snapdragon phone keeps every language', () {
    final offered = offeredVoiceLanguages({
      for (final l in VoiceLanguage.available) l: _snapdragonNpu,
    });

    expect(offered, VoiceLanguage.available);
  });

  test('offline or failed checks hide nothing', () {
    final offered = offeredVoiceLanguages({
      VoiceLanguage.german: _offline,
      VoiceLanguage.french: null,
    });

    expect(offered, VoiceLanguage.available);
  });

  test('only the languages without a build are hidden', () {
    final offered = offeredVoiceLanguages({
      VoiceLanguage.german: _pixelNoBuild,
      VoiceLanguage.french: _snapdragonNpu,
    });

    expect(offered, isNot(contains(VoiceLanguage.german)));
    expect(offered, contains(VoiceLanguage.french));
    expect(offered, contains(VoiceLanguage.english));
  });
}
