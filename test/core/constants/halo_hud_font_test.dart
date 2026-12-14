import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/halo_hud_font.dart';

void main() {
  group('HaloHudFont', () {
    test('clamps to 8–16 and defaults to 8', () {
      expect(HaloHudFont.defaultSize, 8);
      expect(HaloHudFont.clamp(7), 8);
      expect(HaloHudFont.clamp(10), 10);
      expect(HaloHudFont.clamp(16), 16);
      expect(HaloHudFont.clamp(17), 16);
    });

    test('firmware glyphs are 8px until size 16', () {
      expect(HaloHudFont.firmwareSize(8), 8);
      expect(HaloHudFont.firmwareSize(10), 8);
      expect(HaloHudFont.firmwareSize(15), 8);
      expect(HaloHudFont.firmwareSize(16), 16);
    });
  });
}
