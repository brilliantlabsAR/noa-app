import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/halo_device_bus.dart';

void main() {
  group('BleSendQueue', () {
    test('runs concurrent enqueues strictly in order', () async {
      final queue = BleSendQueue();
      final order = <int>[];

      final first = queue.enqueue(() async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        order.add(1);
      });
      final second = queue.enqueue(() async {
        order.add(2);
      });
      final third = queue.enqueue(() async {
        order.add(3);
      });

      await Future.wait([first, second, third]);
      expect(order, [1, 2, 3]);
    });

    test('continues chain after an operation throws', () async {
      final queue = BleSendQueue();

      await expectLater(
        queue.enqueue(() async {
          throw StateError('ble fail');
        }),
        throwsStateError,
      );

      var ran = false;
      await queue.enqueue(() async {
        ran = true;
      });
      expect(ran, isTrue);
    });
  });

  group('BleTrafficClass', () {
    test('infers class from protocol flags', () {
      expect(HaloDeviceBus.trafficClassForFlag(0x14), BleTrafficClass.photo);
      expect(
        HaloDeviceBus.trafficClassForFlag(0x52),
        BleTrafficClass.displayHeavy,
      );
      expect(
        HaloDeviceBus.trafficClassForFlag(0x70),
        BleTrafficClass.displayLight,
      );
      expect(
        HaloDeviceBus.trafficClassForFlag(0x71),
        BleTrafficClass.displayLight,
      );
      expect(HaloDeviceBus.trafficClassForFlag(0x22), BleTrafficClass.control);
    });
  });
}
