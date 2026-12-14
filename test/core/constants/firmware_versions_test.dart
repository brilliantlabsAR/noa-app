import 'package:brilliant_ble/brilliant_device.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/firmware_versions.dart';

void main() {
  group('parseHaloVersion', () {
    test('parses release version', () {
      final v = DeviceFirmwareVersions.parseHaloVersion('0.8.5');
      expect(v, isNotNull);
      expect(v!.major, 0);
      expect(v.minor, 8);
      expect(v.patch, 5);
      expect(v.suffix, '');
    });

    test('parses debug suffix', () {
      final v = DeviceFirmwareVersions.parseHaloVersion('0.8.5-debug');
      expect(v, isNotNull);
      expect(v!.suffix, 'debug');
    });
  });

  group('isHaloFirmwareUpToDate', () {
    test('release device vs debug bundle needs update', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate('0.8.5', '0.8.5-debug'),
        isFalse,
      );
    });

    test('exact debug match is up to date', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate(
          '0.8.5-debug',
          '0.8.5-debug',
        ),
        isTrue,
      );
    });

    test('exact release match is up to date', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate('0.8.5', '0.8.5'),
        isTrue,
      );
    });

    test('older patch needs update', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate('0.8.5', '0.8.6'),
        isFalse,
      );
    });

    test('bundled 0.8.6 matches device 0.8.6', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate('0.8.6', '0.8.6'),
        isTrue,
      );
    });

    test('device one patch ahead offers downgrade path', () {
      expect(
        DeviceFirmwareVersions.isHaloFirmwareUpToDate('0.8.5', '0.8.4'),
        isFalse,
      );
    });
  });

  group('isValidFirmwareVersion', () {
    test('accepts halo debug suffix', () {
      expect(
        DeviceFirmwareVersions.isValidFirmwareVersion(
          BrilliantDeviceType.halo,
          '0.8.5-debug',
        ),
        isTrue,
      );
    });

    test('rejects standby interrupt banners', () {
      expect(
        DeviceFirmwareVersions.isValidFirmwareVersion(
          BrilliantDeviceType.halo,
          'Standby error: interrupted',
        ),
        isFalse,
      );
      expect(
        DeviceFirmwareVersions.isLikelyLuaNoise('Standby error: interrupted'),
        isTrue,
      );
    });
  });
}
