import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_charging_sleep_policy.dart';

void main() {
  group('shouldLeaveLiveKitForChargingSleep', () {
    test('true only on Halo', () {
      expect(shouldLeaveLiveKitForChargingSleep(glassless: false), isTrue);
      expect(shouldLeaveLiveKitForChargingSleep(glassless: true), isFalse);
    });
  });

  group('shouldRejoinLiveKitAfterChargerUnplug', () {
    test(
      'true when Halo still in charging sleep and NOA was not turned Off',
      () {
        expect(
          shouldRejoinLiveKitAfterChargerUnplug(
            glassless: false,
            chargingSleepAsleep: true,
            manuallyDisconnected: false,
          ),
          isTrue,
        );
      },
    );

    test('false when user disconnected NOA during charge', () {
      expect(
        shouldRejoinLiveKitAfterChargerUnplug(
          glassless: false,
          chargingSleepAsleep: true,
          manuallyDisconnected: true,
        ),
        isFalse,
      );
    });

    test('false in phone mode or when not asleep', () {
      expect(
        shouldRejoinLiveKitAfterChargerUnplug(
          glassless: true,
          chargingSleepAsleep: true,
          manuallyDisconnected: false,
        ),
        isFalse,
      );
      expect(
        shouldRejoinLiveKitAfterChargerUnplug(
          glassless: false,
          chargingSleepAsleep: false,
          manuallyDisconnected: false,
        ),
        isFalse,
      );
      expect(
        shouldRejoinLiveKitAfterChargerUnplug(
          glassless: false,
          chargingSleepAsleep: false,
          manuallyDisconnected: false,
          liveKitPausedForCharging: true,
        ),
        isTrue,
      );
    });
  });

  group('shouldHonourChargingPauseOnBleReconnect', () {
    test('keeps LiveKit parked only while the charging hold is active', () {
      expect(
        shouldHonourChargingPauseOnBleReconnect(
          liveKitPausedForCharging: true,
          chargingSleepAsleep: true,
        ),
        isTrue,
      );
    });

    test('stale pause (hold idle) must not block recovery', () {
      expect(
        shouldHonourChargingPauseOnBleReconnect(
          liveKitPausedForCharging: true,
          chargingSleepAsleep: false,
        ),
        isFalse,
      );
      expect(
        shouldHonourChargingPauseOnBleReconnect(
          liveKitPausedForCharging: false,
          chargingSleepAsleep: true,
        ),
        isFalse,
      );
    });
  });

  group('shouldSkipPhotoCaptureForChargingHold', () {
    test('true on Halo while charging or charging-asleep after unplug', () {
      expect(
        shouldSkipPhotoCaptureForChargingHold(
          glassless: false,
          isCharging: true,
        ),
        isTrue,
      );
      expect(
        shouldSkipPhotoCaptureForChargingHold(
          glassless: false,
          isCharging: false,
          chargingSleepAsleep: true,
        ),
        isTrue,
      );
    });

    test('false when unplugged, awake, or in phone mode', () {
      expect(
        shouldSkipPhotoCaptureForChargingHold(
          glassless: false,
          isCharging: false,
        ),
        isFalse,
      );
      expect(
        shouldSkipPhotoCaptureForChargingHold(
          glassless: true,
          isCharging: true,
        ),
        isFalse,
      );
    });
  });
}
