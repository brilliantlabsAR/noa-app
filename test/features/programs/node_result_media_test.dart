import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';

void main() {
  group('NodeResultMedia', () {
    test('unwrapCloudResult lifts image from nested output envelope', () {
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF]);
      final b64 = base64Encode(jpeg);
      final api = <String, dynamic>{
        'id': 'exec-1',
        'userId': 'user-1',
        'programId': 'prog-1',
        'nodeId': 'node-1',
        // Backend output key is camelCase (noaapi config_migrate).
        'output': <String, dynamic>{'editedImage': b64},
      };

      final unwrapped = NodeResultMedia.unwrapCloudResult(api);
      expect(unwrapped['imageBytes'], jpeg);
      expect(unwrapped['editedImage'], jpeg);
    });

    test('extractDisplayText avoids serializing execution envelope', () {
      final api = <String, dynamic>{
        'id': 'exec-1',
        'userId': 'user-1',
        'programId': 'prog-1',
        'nodeId': 'node-1',
        'idName': 'aiImageEdit',
      };

      expect(NodeResultMedia.extractDisplayText(api), isEmpty);
    });

    test('resolveConfigSlot keeps Uint8List without stringifying', () {
      final wav = Uint8List.fromList([0x52, 0x49, 0x46, 0x46]);
      final resolved = NodeResultMedia.resolveConfigSlot(wav, {});
      expect(resolved, wav);
    });

    test('isSerializedByteListPath detects List.toString paths', () {
      expect(
        NodeResultMedia.isSerializedByteListPath('[82, 73, 70, 70]'),
        isTrue,
      );
      expect(
        NodeResultMedia.isSerializedByteListPath('Microphone.audioBytes'),
        isFalse,
      );
    });

    test('extractPlayMediaDisplayText reads text not map dump', () {
      final playResult = <String, dynamic>{
        'status': 'success',
        'text': 'This is a basketball on the court.',
      };
      expect(
        NodeResultMedia.extractPlayMediaDisplayText(playResult),
        'This is a basketball on the court.',
      );
    });

    test(
      'binarySlotTemplate uses flat saveAs when saveAs equals outputKey',
      () {
        expect(
          NodeResultMedia.binarySlotTemplate(
            outputKey: 'noa_result',
            saveAs: 'noa_result',
          ),
          '{{noa_result}}',
        );
      },
    );

    test('binarySlotTemplate prefers saveAs.field path', () {
      expect(
        NodeResultMedia.binarySlotTemplate(
          outputKey: 'imageBytes',
          saveAs: 'camera_snap',
        ),
        '{{camera_snap.imageBytes}}',
      );
      expect(
        NodeResultMedia.binarySlotTemplate(outputKey: 'audioBytes'),
        '{{audioBytes}}',
      );
    });

    test('resolveImageSlot extracts from full upstream result map', () {
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF]);
      final context = <String, dynamic>{
        'cam': {'success': true, 'imageBytes': jpeg},
      };
      expect(NodeResultMedia.resolveImageSlot('cam', context), jpeg);
      expect(NodeResultMedia.resolveImageSlot('{{cam}}', context), isNull);
    });

    test('unwrapCloudResult does not stack overflow on API envelope', () {
      final api = <String, dynamic>{
        'id': 'exec-1',
        'userId': 'user-1',
        'programId': 'prog-1',
        'nodeId': 'node-1',
        'output': <String, dynamic>{'type': 'noaAi', 'label': 'Analyze'},
      };
      expect(() => NodeResultMedia.unwrapCloudResult(api), returnsNormally);
      final unwrapped = NodeResultMedia.unwrapCloudResult(api);
      expect(NodeResultMedia.extractDisplayText(unwrapped), isEmpty);
    });

    test('hasPlayableAudioBytes rejects empty and image payloads', () {
      expect(NodeResultMedia.hasPlayableAudioBytes(null), isFalse);
      expect(NodeResultMedia.hasPlayableAudioBytes(Uint8List(0)), isFalse);
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      expect(NodeResultMedia.hasPlayableAudioBytes(jpeg), isFalse);
      final wav = Uint8List.fromList([
        0x52,
        0x49,
        0x46,
        0x46,
        0x00,
        0x00,
        0x00,
        0x00,
        0x57,
        0x41,
        0x56,
        0x45,
      ]);
      expect(NodeResultMedia.hasPlayableAudioBytes(wav), isTrue);
    });

    test('extractAudioBytes reads audioBytes key', () {
      final wav = Uint8List.fromList([0x52, 0x49, 0x46, 0x46]);
      expect(NodeResultMedia.extractAudioBytes({'audioBytes': wav}), wav);
    });

    test('extractImageBytes rejects WAV bytes without image signature', () {
      final wav = Uint8List.fromList([
        0x52,
        0x49,
        0x46,
        0x46,
        0x00,
        0x00,
        0x00,
        0x00,
        0x57,
        0x41,
        0x56,
        0x45,
      ]);
      expect(NodeResultMedia.extractImageBytes(wav), isNull);
      expect(NodeResultMedia.extractImageBytes({'imageBytes': wav}), isNull);
    });

    test('findLatestWiredImageBytes ignores implicit audio wire keys', () {
      final wav = Uint8List.fromList([
        0x52,
        0x49,
        0x46,
        0x46,
        0x00,
        0x00,
        0x00,
        0x00,
        0x57,
        0x41,
        0x56,
        0x45,
      ]);
      final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]);
      final context = <String, dynamic>{
        '__implicit_audio_mic_to_play': wav,
        '__implicit_img_cam_to_play': jpeg,
      };
      expect(NodeResultMedia.findLatestWiredImageBytes(context), jpeg);
      expect(NodeResultMedia.findLatestWiredAudioBytes(context), wav);
    });

    test('extractDisplayText ignores diagnostic warning message', () {
      // Play Media with no media: its status message must not be wired
      // downstream (TTS spoke "No media found to play").
      final noMedia = <String, dynamic>{
        'status': 'warning',
        'message': 'No media found to play',
      };
      expect(NodeResultMedia.extractDisplayText(noMedia), isEmpty);
      expect(NodeResultMedia.extractPlayMediaDisplayText(noMedia), isNull);
      for (final status in ['skipped', 'error', 'failed']) {
        expect(
          NodeResultMedia.extractDisplayText(<String, dynamic>{
            'status': status,
            'message': 'diagnostic',
          }),
          isEmpty,
        );
      }
    });

    test('extractDisplayText keeps text on skipped results', () {
      expect(
        NodeResultMedia.extractDisplayText(<String, dynamic>{
          'status': 'skipped',
          'message': 'Voice is in use',
          'text': 'Hello there',
        }),
        'Hello there',
      );
    });

    test('extractDisplayText keeps message on success payloads', () {
      expect(
        NodeResultMedia.extractDisplayText(<String, dynamic>{
          'status': 'success',
          'message': 'Build finished',
        }),
        'Build finished',
      );
    });

    test('extractDisplayText reads title from JSON body maps', () {
      expect(
        NodeResultMedia.extractDisplayText(<String, dynamic>{
          'body': <String, dynamic>{
            'title': 'delectus aut autem',
            'completed': false,
          },
        }),
        'delectus aut autem',
      );
    });

    test(
      'formatForTemplateInterpolation uses display text not Map.toString',
      () {
        final narrative = <String, dynamic>{
          'output': <String, dynamic>{
            'success': true,
            'formatted_response': 'Met at the office today.',
          },
          'text': 'Met at the office today.',
        };
        expect(
          NodeResultMedia.formatForTemplateInterpolation(narrative),
          'Met at the office today.',
        );
        expect(
          NodeResultMedia.formatForTemplateInterpolation(narrative['output']),
          'Met at the office today.',
        );
      },
    );

    test('slimTextResultForCloud compacts narrative maps to text', () {
      final slim = NodeResultMedia.slimTextResultForCloud(<String, dynamic>{
        'output': <String, dynamic>{
          'formatted_response': 'Three meetings downtown.',
          'results': <Map<String, dynamic>>[
            <String, dynamic>{'text': 'long caption'},
          ],
        },
        'text': 'Three meetings downtown.',
      });
      expect(slim?['text'], 'Three meetings downtown.');
      expect(slim?['output'], <String, dynamic>{
        'text': 'Three meetings downtown.',
      });
      expect(slim?.containsKey('results'), isFalse);
    });

    test('slimTextResultForCloud drops failed upstream results', () {
      expect(
        NodeResultMedia.slimTextResultForCloud(<String, dynamic>{
          'ok': false,
          'success': false,
          'error': 'boom',
        }),
        isNull,
      );
    });

    test('findLatestWiredImageBytes prefers nearest (last-wired) producer', () {
      final cameraJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01]);
      final aiJpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x02]);
      // Insertion order mirrors execution order: Camera first, AI Image last.
      final context = <String, dynamic>{
        '__implicit_img_camera_to_display': cameraJpeg,
        '__implicit_img_aiImage_to_display': aiJpeg,
      };
      expect(NodeResultMedia.findLatestWiredImageBytes(context), aiJpeg);
    });
  });

  group('looksLikeEncodedMedia', () {
    final bigBase64 = base64Encode(Uint8List(4096));

    test('a data URI is media', () {
      expect(
        NodeResultMedia.looksLikeEncodedMedia('data:image/png;base64,iVBOR'),
        isTrue,
      );
    });

    test('a long base64 string is media', () {
      expect(NodeResultMedia.looksLikeEncodedMedia(bigBase64), isTrue);
    });

    test('short strings, prose and URLs are not', () {
      expect(NodeResultMedia.looksLikeEncodedMedia('aGVsbG8='), isFalse);
      expect(
        NodeResultMedia.looksLikeEncodedMedia(
          List.filled(300, 'word').join(' '),
        ),
        isFalse,
      );
      expect(
        NodeResultMedia.looksLikeEncodedMedia(
          'https://example.test/${'a' * 2000}?x=1',
        ),
        isFalse,
      );
    });
  });
}
