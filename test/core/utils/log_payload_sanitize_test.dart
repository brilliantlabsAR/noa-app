import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/log_payload_sanitize.dart';

void main() {
  group('LogPayloadSanitizer.sanitize', () {
    test('truncates imageBytes base64 string regardless of length', () {
      final base64 = 'A' * 5000;
      final out = LogPayloadSanitizer.sanitize({
        'output': {'imageBytes': base64},
      });

      expect(out, isA<Map>());
      final imageBytes =
          ((out as Map)['output'] as Map)['imageBytes'] as String;
      expect(imageBytes, startsWith('<imageBytes len=5000'));
      expect(imageBytes.length, lessThan(200));
      expect(imageBytes, isNot(contains('AAAA')));
    });

    test('truncates Uint8List and large int lists', () {
      final out = LogPayloadSanitizer.sanitize({
        'imageBytes': Uint8List(4096),
        'list': List<int>.filled(128, 1),
      }) as Map;

      expect(out['imageBytes'], '<bytes 4.0KB>');
      expect(out['list'], '<int-list len=128>');
    });

    test('preserves short non-binary strings', () {
      final out = LogPayloadSanitizer.sanitize({
        'message': 'hello',
        'status': 'ok',
      }) as Map;

      expect(out['message'], 'hello');
      expect(out['status'], 'ok');
    });

    test('redacts realtimeApiKey in LiveKit token POST body', () {
      const key = 'sk-proj-abcdefghijklmnopqrstuvwxyz1234567890';
      final out = LogPayloadSanitizer.sanitize({'realtimeApiKey': key}) as Map;

      expect(out['realtimeApiKey'], '<redacted len=${key.length}>');
      expect(out['realtimeApiKey'], isNot(contains('sk-proj')));
    });

    test('redacts OpenAI and Gemini keys by value shape', () {
      const openAi = 'sk-proj-abcdefghijklmnopqrstuvwxyz1234567890';
      final gemini = 'AIza${'A' * 35}';
      const geminiAuth = 'AQ.Ab8RN6LfakeKey_abc-123.xyz789';
      final out = LogPayloadSanitizer.sanitize({
        'note': openAi,
        'other': gemini,
        'auth': geminiAuth,
      }) as Map;

      expect(out['note'], startsWith('<redacted api-key'));
      expect(out['other'], startsWith('<redacted api-key'));
      expect(out['auth'], startsWith('<redacted api-key'));
    });
  });

  group('LogPayloadSanitizer.truncateText', () {
    test('sanitizes JSON text with imageBytes field', () {
      final json =
          '{"output":{"imageBytes":"${'B' * 8000}","mimeType":"image/png"}}';
      final out = LogPayloadSanitizer.truncateText(json);

      expect(out, contains('imageBytes'));
      expect(out, contains('len=8000'));
      expect(out, contains('mimeType'));
      expect(out, contains('image/png'));
      expect(out.length, lessThan(500));
    });

    test('sanitizes JSON text with realtimeApiKey field', () {
      const key = 'sk-proj-secretkeyvalue1234567890123456789012';
      final json = '{"realtimeApiKey":"$key"}';
      final out = LogPayloadSanitizer.truncateText(json);

      expect(out, contains('realtimeApiKey'));
      expect(out, contains('<redacted len=${key.length}>'));
      expect(out, isNot(contains('sk-proj')));
    });
  });

  group('LogPayloadSanitizer.maskEmail', () {
    test('keeps the first letter and the domain', () {
      expect(
        LogPayloadSanitizer.maskEmail(' luke@example.com '),
        'l***@example.com',
      );
    });

    test('no local part or no @ gives no email at all', () {
      expect(LogPayloadSanitizer.maskEmail('@example.com'), '***');
      expect(LogPayloadSanitizer.maskEmail('not-an-email'), '***');
      expect(LogPayloadSanitizer.maskEmail(''), '***');
    });
  });
}
