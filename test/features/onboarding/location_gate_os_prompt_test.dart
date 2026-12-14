import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:noa/features/onboarding/services/location_gate_os_prompt.dart';

void main() {
  group('LocationGateOsPrompt.isLikelyDroppedAndroidPrompt', () {
    test('treats instant Android denied as a dropped dialog', () {
      expect(
        LocationGateOsPrompt.isLikelyDroppedAndroidPrompt(
          result: LocationPermission.denied,
          elapsed: const Duration(milliseconds: 40),
          isAndroid: true,
        ),
        isTrue,
      );
    });

    test('does not treat a real deny after the user saw the dialog', () {
      expect(
        LocationGateOsPrompt.isLikelyDroppedAndroidPrompt(
          result: LocationPermission.denied,
          elapsed: const Duration(seconds: 2),
          isAndroid: true,
        ),
        isFalse,
      );
    });

    test('does not treat grant or iOS as dropped', () {
      expect(
        LocationGateOsPrompt.isLikelyDroppedAndroidPrompt(
          result: LocationPermission.whileInUse,
          elapsed: const Duration(milliseconds: 20),
          isAndroid: true,
        ),
        isFalse,
      );
      expect(
        LocationGateOsPrompt.isLikelyDroppedAndroidPrompt(
          result: LocationPermission.denied,
          elapsed: const Duration(milliseconds: 20),
          isAndroid: false,
        ),
        isFalse,
      );
    });
  });
}
