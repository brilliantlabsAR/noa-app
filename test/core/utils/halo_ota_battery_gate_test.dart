import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/halo_ota_battery_gate.dart';

void main() {
  group('canStartHaloFirmwareUpdate', () {
    test('allows at or above 20 %', () {
      expect(canStartHaloFirmwareUpdate(20, false), isTrue);
      expect(canStartHaloFirmwareUpdate(85, false), isTrue);
    });

    test('blocks below 20 % when not charging', () {
      expect(canStartHaloFirmwareUpdate(19, false), isFalse);
      expect(canStartHaloFirmwareUpdate(0, false), isFalse);
    });

    test('charging allows any level, even unknown', () {
      expect(canStartHaloFirmwareUpdate(5, true), isTrue);
      expect(canStartHaloFirmwareUpdate(null, true), isTrue);
    });

    test('unknown battery and not charging is blocked', () {
      expect(canStartHaloFirmwareUpdate(null, false), isFalse);
    });
  });

  group('HaloOtaBatteryGate.blockedMessage', () {
    test('null when allowed', () {
      expect(HaloOtaBatteryGate.blockedMessage(40, false), isNull);
      expect(HaloOtaBatteryGate.blockedMessage(10, true), isNull);
    });

    test('checking wording when battery unknown', () {
      expect(
        HaloOtaBatteryGate.blockedMessage(null, false),
        HaloOtaBatteryGate.checkingMessage,
      );
    });

    test('shows current percent when low', () {
      expect(
        HaloOtaBatteryGate.blockedMessage(18, false),
        'Halo is at 18%. Charge Halo to 20% or put it on the charger to update.',
      );
    });
  });

  group('HaloOtaBatteryGate.parseReplReply', () {
    test('parses level and charging', () {
      final report = HaloOtaBatteryGate.parseReplReply('57.8,true\n');
      expect(report?.percent, 57);
      expect(report?.isCharging, isTrue);
    });

    test('not charging', () {
      final report = HaloOtaBatteryGate.parseReplReply('12,false');
      expect(report?.percent, 12);
      expect(report?.isCharging, isFalse);
    });

    test('missing battery API or junk is null', () {
      expect(HaloOtaBatteryGate.parseReplReply('-1,false'), isNull);
      expect(HaloOtaBatteryGate.parseReplReply('nil'), isNull);
      expect(HaloOtaBatteryGate.parseReplReply(''), isNull);
    });
  });
}
