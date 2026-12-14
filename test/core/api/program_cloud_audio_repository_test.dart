import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/program_cloud_audio.dart';

void main() {
  group('CloudSttTooLargeException.throwIfTooLarge', () {
    test('does not throw at the 10 MiB limit', () {
      expect(
        () => CloudSttTooLargeException.throwIfTooLarge(
          CloudSttTooLargeException.maxBytes,
        ),
        returnsNormally,
      );
    });

    test('throws before POST when audio exceeds 10 MiB', () {
      expect(
        () => CloudSttTooLargeException.throwIfTooLarge(
          CloudSttTooLargeException.maxBytes + 1,
        ),
        throwsA(isA<CloudSttTooLargeException>()),
      );
    });
  });

  group('CloudSttResult.fromJson', () {
    test('maps text and optional fields', () {
      final parsed = CloudSttResult.fromJson({
        'text': 'hello',
        'language': 'en',
        'durationMs': 42,
        'provider': 'cloud',
        'model': 'stt',
      });
      expect(parsed.text, 'hello');
      expect(parsed.language, 'en');
      expect(parsed.durationMs, 42);
      expect(parsed.provider, 'cloud');
      expect(parsed.model, 'stt');
    });
  });
}
