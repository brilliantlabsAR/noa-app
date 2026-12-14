import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/simple/utils/node_result_preview.dart';

void main() {
  group('NodeResultPreview.from', () {
    test('null and empty text show nothing', () {
      expect(NodeResultPreview.from(null), isNull);
      expect(NodeResultPreview.from('   '), isNull);
    });

    test('plain text and AI text results read as text', () {
      expect(NodeResultPreview.from('hello')!.text, 'hello');
      final ai = NodeResultPreview.from({'text': 'Menu: soup 5'})!;
      expect(ai.kind, NodeResultPreviewKind.text);
      expect(ai.copyText, 'Menu: soup 5');
    });

    test('an HTTP reply reads as JSON, and bytes never leak into it', () {
      final p = NodeResultPreview.from({
        'statusCode': 200,
        'body': 'ok',
        'blob': Uint8List(3),
      })!;
      expect(p.kind, NodeResultPreviewKind.json);
      expect(p.copyText, contains('"statusCode": 200'));
      expect(p.copyText, contains('<3 bytes>'));
    });
  });
}
