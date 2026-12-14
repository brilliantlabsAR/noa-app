import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/device_constants.dart';

void main() {
  group('HaloMicGain.wireByte', () {
    test('offsets by 10 so the unsigned TxCode byte covers -10..10', () {
      expect(HaloMicGain.wireByte(-10), 0);
      expect(HaloMicGain.wireByte(0), 10);
      expect(HaloMicGain.wireByte(10), 20);
    });

    test('clamps out-of-range gains', () {
      expect(HaloMicGain.wireByte(-50), 0);
      expect(HaloMicGain.wireByte(99), 20);
    });

    test('default gain matches the Lua MIC_GAIN_DEFAULT of 3', () {
      expect(HaloMicGain.defaultGain, 3);
    });
  });
}
