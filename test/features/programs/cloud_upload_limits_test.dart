import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/features/programs/simple/constants/cloud_upload_limits.dart';

void main() {
  String base64Of(int rawBytes) => 'A' * (rawBytes * 4 ~/ 3);

  group('CloudUploadLimits.tooLargeMessage', () {
    test('no attachments is fine', () {
      expect(CloudUploadLimits.tooLargeMessage('Noa AI', null), isNull);
      expect(CloudUploadLimits.tooLargeMessage('Noa AI', {}), isNull);
    });

    test('a 30 s recording fits', () {
      // 30 s of 16 kHz 16-bit mono WAV.
      final message = CloudUploadLimits.tooLargeMessage('Noa AI', {
        'audio': base64Of(30 * 32000 + 44),
      });
      expect(message, isNull);
    });

    test('a photo over 2.5 MB is named with its size', () {
      final message = CloudUploadLimits.tooLargeMessage('Describe', {
        'image': 'data:image/jpeg;base64,${base64Of(3 * 1024 * 1024)}',
      });
      expect(message, startsWith('Describe — This photo is too large'));
      expect(message, contains('3.0 MB, max 2.5 MB'));
    });

    test('a photo under the limit fits', () {
      final message = CloudUploadLimits.tooLargeMessage('Describe', {
        'image': 'data:image/jpeg;base64,${base64Of(800 * 1024)}',
      });
      expect(message, isNull);
    });

    test('a recording too long for the request asks for a shorter one', () {
      final message = CloudUploadLimits.tooLargeMessage('Noa AI', {
        'audio': base64Of(3500 * 1024),
      });
      expect(message, startsWith('Noa AI — This recording is too long'));
    });

    test('a server 413 is recognised, other errors are not', () {
      expect(
        CloudUploadLimits.isTooLargeError(
          const ApiException(
            type: ApiExceptionType.validation,
            message: 'Request too large',
            statusCode: 413,
          ),
        ),
        isTrue,
      );
      expect(
        CloudUploadLimits.isTooLargeError(
          const ApiException(
            type: ApiExceptionType.server,
            message: 'boom',
            statusCode: 500,
          ),
        ),
        isFalse,
      );
      expect(CloudUploadLimits.isTooLargeError(Exception('x')), isFalse);
    });

    test('the refused message names the recording or the photo', () {
      expect(
        CloudUploadLimits.rejectedMessage('Noa AI', {'audio': 'UklGR'}),
        startsWith('Noa AI — This recording is too long'),
      );
      expect(
        CloudUploadLimits.rejectedMessage('Describe', {
          'image': 'data:image/jpeg;base64,/9j/',
        }),
        startsWith('Describe — This photo is too large'),
      );
    });

    test('a photo under a custom slot name is still called a photo', () {
      final big = base64Of(3 * 1024 * 1024);
      expect(
        CloudUploadLimits.tooLargeMessage('Describe', {
          'snapshot': big,
        }, imageKey: 'snapshot'),
        startsWith('Describe — This photo is too large'),
      );
      expect(
        CloudUploadLimits.rejectedMessage('Describe', {
          'snapshot': 'abc',
        }, imageKey: 'snapshot'),
        startsWith('Describe — This photo is too large'),
      );
    });

    test('several photos together over the request limit', () {
      final photo = 'data:image/jpeg;base64,${base64Of(2 * 1024 * 1024)}';
      final message = CloudUploadLimits.tooLargeMessage('Compare', {
        'image': photo,
        'image2': photo,
      });
      expect(message, startsWith('Compare — These photos are too large'));
    });
  });
}
