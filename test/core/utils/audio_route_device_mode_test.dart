import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/core/utils/audio_route_device_mode.dart';

void main() {
  group('shouldApplyProfileAudioRoute', () {
    test('preserves local headphones when profile returns bluetooth', () {
      expect(
        AudioRouteDeviceMode.shouldApplyProfileAudioRoute(
          localRoute: AudioConstants.headphones,
          profileRoute: AudioConstants.bluetooth,
        ),
        isFalse,
      );
    });

    test('applies profile speaker when local differs', () {
      expect(
        AudioRouteDeviceMode.shouldApplyProfileAudioRoute(
          localRoute: AudioConstants.bluetooth,
          profileRoute: AudioConstants.speaker,
        ),
        isTrue,
      );
    });

    test('skips when routes already match', () {
      expect(
        AudioRouteDeviceMode.shouldApplyProfileAudioRoute(
          localRoute: AudioConstants.speaker,
          profileRoute: AudioConstants.speaker,
        ),
        isFalse,
      );
    });
  });

  group('profileApiRoute', () {
    test('maps headphones to bluetooth for API sync', () {
      expect(
        AudioRouteDeviceMode.profileApiRoute(AudioConstants.headphones),
        AudioConstants.bluetooth,
      );
    });
  });
}
