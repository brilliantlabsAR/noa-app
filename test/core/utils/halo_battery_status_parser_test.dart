import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/device_constants.dart';
import 'package:noa/core/utils/halo_battery_status_parser.dart';

void main() {
  group('HaloBatteryStatusParser', () {
    test('returns null for empty or wrong flag', () {
      expect(HaloBatteryStatusParser.parse(const []), isNull);
      expect(HaloBatteryStatusParser.parse(const [0x0A, 50]), isNull);
    });

    test('returns null when level byte is missing', () {
      expect(
        HaloBatteryStatusParser.parse(const [DeviceDataFlags.batteryStatus]),
        isNull,
      );
    });

    test('legacy 2-byte packet is percent only, not charging', () {
      final report = HaloBatteryStatusParser.parse(const [
        DeviceDataFlags.batteryStatus,
        64,
      ]);
      expect(report, isNotNull);
      expect(report!.percent, 64);
      expect(report.isCharging, isFalse);
    });

    test('3-byte packet with charging=1', () {
      final report = HaloBatteryStatusParser.parse(const [
        DeviceDataFlags.batteryStatus,
        80,
        1,
      ]);
      expect(report, isNotNull);
      expect(report!.percent, 80);
      expect(report.isCharging, isTrue);
    });

    test('3-byte packet with charging=0', () {
      final report = HaloBatteryStatusParser.parse(const [
        DeviceDataFlags.batteryStatus,
        12,
        0,
      ]);
      expect(report!.percent, 12);
      expect(report.isCharging, isFalse);
    });

    test('0 is a failed battery read: level unknown, charging kept', () {
      final report = HaloBatteryStatusParser.parse(const [
        DeviceDataFlags.batteryStatus,
        0,
        1,
      ]);
      expect(report, isNotNull);
      expect(report!.percent, isNull);
      expect(report.isCharging, isTrue);
    });

    test('clamps percent to 0–100', () {
      expect(
        HaloBatteryStatusParser.parse(const [
          DeviceDataFlags.batteryStatus,
          255,
          1,
        ])!.percent,
        100,
      );
    });
  });
}
