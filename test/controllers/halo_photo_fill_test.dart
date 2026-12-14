import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:noa/controllers/display_controller.dart';

/// A solid white picture of [w]×[h]: anything black inside the circle after
/// processing is glass the picture failed to cover.
Uint8List _white(int w, int h) {
  final image = img.Image(width: w, height: h, numChannels: 3);
  img.fill(image, color: img.ColorRgb8(255, 255, 255));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  const shapes = {
    'wide 2:1 (the Bugatti)': [1200, 600],
    'very wide 4:1': [2000, 500],
    'tall 2:3': [1024, 1537],
    'very tall 1:4': [400, 1600],
    'square': [754, 752],
    'small': [64, 40],
  };

  for (final entry in shapes.entries) {
    test('${entry.key} fills the whole circle, nothing blank', () {
      final out = img.decodePng(
        haloPhotoPngForTest(_white(entry.value[0], entry.value[1])),
      )!;
      expect(out.width, out.height);
      final r = out.width / 2;
      var blank = 0;
      for (var y = 0; y < out.height; y++) {
        for (var x = 0; x < out.width; x++) {
          final dx = x + 0.5 - r;
          final dy = y + 0.5 - r;
          // Inside the circle (less the anti-aliased rim).
          if (dx * dx + dy * dy < (r - 1) * (r - 1) &&
              out.getPixel(x, y).r < 128) {
            blank++;
          }
        }
      }
      expect(blank, 0, reason: '$blank blank pixels inside the circle');
    });
  }
}
