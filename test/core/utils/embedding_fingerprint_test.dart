import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/embedding_validation.dart';
import 'package:noa/services/image_caption_publish_payload.dart';

void main() {
  test('crc32Of matches the zlib check value', () {
    // Standard IEEE CRC-32 check: crc32("123456789") == 0xCBF43926.
    final bytes = Uint8List.fromList('123456789'.codeUnits);
    expect(crc32Of(bytes), 0xCBF43926);
  });

  test('fingerprint reads the head back from the exact wire bytes', () {
    final embedding = List<double>.generate(768, (i) => (i - 384) / 1000);
    final wire = ImageCaptionPublishPayload.embeddingWireBytes(embedding);
    final fp = fingerprintEmbeddingBytes(wire);
    expect(fp.byteLength, 3072);
    expect(fp.head.length, 4);
    expect(fp.head[0], closeTo(-0.384, 1e-6));
    expect(fp.head[3], closeTo(-0.381, 1e-6));
    expect(fp.crc32Hex.length, 8);
    expect(fp.logLabel, startsWith('crc32=${fp.crc32Hex} bytes=3072 head=['));
    expect(fp.headLabel, '[-0.3840, -0.3830, -0.3820, -0.3810]');
  });

  test('a single flipped byte changes the crc', () {
    final embedding = List<double>.filled(8, 0.25);
    final a = ImageCaptionPublishPayload.embeddingWireBytes(embedding);
    final b = Uint8List.fromList(a);
    b[5] ^= 0x01;
    expect(
      fingerprintEmbeddingBytes(a).crc32,
      isNot(fingerprintEmbeddingBytes(b).crc32),
    );
  });
}
