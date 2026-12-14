import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/halo_charging_probe_frames.dart';

void main() {
  group('HaloChargingProbeFrames', () {
    test('text frames skip 0x01 binary notifications', () {
      expect(
        HaloChargingProbeFrames.isTextFrame(const [0x01, 0xFE, 0x00]),
        isFalse,
      );
      expect(HaloChargingProbeFrames.isTextFrame(const []), isFalse);
      expect(HaloChargingProbeFrames.isTextFrame('0.9.1'.codeUnits), isTrue);
    });

    test('only heartbeat (timeout) keepalive counts as hold heartbeat', () {
      expect(
        HaloChargingProbeFrames.isHoldHeartbeat(const [0xFE, 0x00]),
        isTrue,
      );
      expect(HaloChargingProbeFrames.isHoldHeartbeat(const [0xFE]), isTrue);
      expect(
        HaloChargingProbeFrames.isHoldHeartbeat(const [0xFE, 0x02]),
        isFalse,
      );
      expect(
        HaloChargingProbeFrames.isHoldHeartbeat(const [0x0C, 50, 1]),
        isFalse,
      );
    });

    test('REPL firmware check failures are retryable', () {
      expect(
        HaloChargingProbeFrames.isReplFirmwareCheckFailure(
          const FormatException('Invalid UTF-8 byte'),
        ),
        isTrue,
      );
      expect(
        HaloChargingProbeFrames.isReplFirmwareCheckFailure(
          Exception('REPL firmware check failed after 3 attempts'),
        ),
        isTrue,
      );
      expect(
        HaloChargingProbeFrames.isReplFirmwareCheckFailure(
          Exception('Script upload failed'),
        ),
        isFalse,
      );
    });
  });

  group('HaloChargingProbeObserver', () {
    test('no frames means no charging hold', () {
      final observer = HaloChargingProbeObserver();
      observer.add(const [0x00, 0x00]); // data ACK
      expect(observer.indicatesChargingHold, isFalse);
    });

    test('heartbeat keepalive indicates charging hold', () {
      final observer = HaloChargingProbeObserver()..add(const [0xFE, 0x00]);
      expect(observer.indicatesChargingHold, isTrue);
      expect(observer.lastBattery, isNull);
    });

    test('battery charging=1 indicates hold, charging=0 alone does not', () {
      final charging = HaloChargingProbeObserver()..add(const [0x0C, 80, 1]);
      expect(charging.indicatesChargingHold, isTrue);
      expect(charging.lastBattery?.percent, 80);

      final unplugged = HaloChargingProbeObserver()..add(const [0x0C, 80, 0]);
      expect(unplugged.indicatesChargingHold, isFalse);

      unplugged.add(const [0xFE, 0x00]);
      expect(unplugged.indicatesChargingHold, isTrue);
      expect(unplugged.lastBattery?.isCharging, isFalse);
    });
  });
}
