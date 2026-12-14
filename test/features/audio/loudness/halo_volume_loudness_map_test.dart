import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/audio/loudness/halo_volume_loudness_map.dart';
import 'package:noa/features/audio/loudness/tts_loudness_params.dart';

void main() {
  group('HaloVolumeLoudnessMap', () {
    test('UI 0–100% maps linearly to firmware 0–45%', () {
      expect(HaloVolumeLoudnessMap.firmwareVolume01(0.0), 0.0);
      expect(HaloVolumeLoudnessMap.firmwareVolumePercent(0.0), 0);
      expect(HaloVolumeLoudnessMap.firmwareVolumePercent(0.8), 48);
      expect(HaloVolumeLoudnessMap.firmwareVolume01(1.0), closeTo(0.6, 1e-9));
      expect(HaloVolumeLoudnessMap.firmwareVolumePercent(1.0), 60);
    });

    test('values above 100% clamp to firmware 45%', () {
      expect(HaloVolumeLoudnessMap.clampUiVolume(1.5), 1.0);
      expect(HaloVolumeLoudnessMap.firmwareVolumePercent(1.5), 60);
    });

    test('label shows UI percent', () {
      expect(HaloVolumeLoudnessMap.volumeLabel(0.85), '85%');
      expect(HaloVolumeLoudnessMap.volumeLabel(1.0), '100%');
      expect(HaloVolumeLoudnessMap.volumeLabel(1.5), '100%');
    });

    test('Dev Tools Boost 100–150% raises makeup +15→+24', () {
      expect(
        HaloVolumeLoudnessMap.boostMakeupGainDb(1.0),
        TtsLoudnessParams.makeupGainDb,
      );
      expect(
        HaloVolumeLoudnessMap.boostMakeupGainDb(1.25),
        closeTo(19.5, 1e-9),
      );
      expect(HaloVolumeLoudnessMap.boostMakeupGainDb(1.5), 24.0);
      expect(HaloVolumeLoudnessMap.isBoost(15.0), isFalse);
      expect(HaloVolumeLoudnessMap.isBoost(19.5), isTrue);
    });

    test('boostUiFromMakeupDb inverse; override below +15 reads 100%', () {
      expect(HaloVolumeLoudnessMap.boostUiFromMakeupDb(12.0), 1.0);
      expect(HaloVolumeLoudnessMap.boostUiFromMakeupDb(15.0), 1.0);
      expect(HaloVolumeLoudnessMap.boostUiFromMakeupDb(24.0), 1.5);
      for (final ui in [1.0, 1.1, 1.25, 1.5]) {
        final db = HaloVolumeLoudnessMap.boostMakeupGainDb(ui);
        expect(
          HaloVolumeLoudnessMap.boostUiFromMakeupDb(db),
          closeTo(ui, 1e-9),
          reason: 'ui=$ui db=$db',
        );
      }
    });
  });
}
