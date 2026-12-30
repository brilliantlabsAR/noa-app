import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/audio_constants.dart';
import 'package:noa/services/audio_management_service.dart';

/// The iPhone "Phone" route: loudspeaker, unless headphones are connected.
void main() {
  String phoneRoute(String? currentType) => AudioManagementService.iosDeviceFor(
    AudioConstants.speaker,
    currentType: currentType,
  );

  test('connected headphones keep the sound and the mic', () {
    // `unknown` is what the native side calls USB, car and AirPlay outputs.
    for (final type in ['bluetooth', 'wired_headset', 'unknown']) {
      expect(phoneRoute(type), AudioConstants.auto, reason: type);
    }
  });

  test('without headphones the loudspeaker is still chosen', () {
    for (final type in ['speaker', 'receiver', null]) {
      expect(phoneRoute(type), AudioConstants.speaker, reason: '$type');
    }
  });

  test('other routes are passed on unchanged', () {
    for (final route in [
      AudioConstants.auto,
      AudioConstants.bluetooth,
      AudioConstants.none,
    ]) {
      expect(
        AudioManagementService.iosDeviceFor(route, currentType: 'bluetooth'),
        route,
      );
    }
  });
}
