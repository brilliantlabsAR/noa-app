import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_constants.dart';
import 'package:noa/services/image_caption_publish_payload.dart';

void main() {
  final captureTs = DateTime.fromMillisecondsSinceEpoch(1_700_000_000_000);
  final uploadTs = DateTime.fromMillisecondsSinceEpoch(1_700_000_001_000);

  group('ImageCaptionPublishPayload', () {
    test('caption record includes caption text and record_kind caption', () {
      final payload = ImageCaptionPublishPayload.captionRecord(
        caption: 'a hand holding a smartphone',
        captureTimestamp: captureTs,
        uploadTimestamp: uploadTs,
        deviceLabel: 'halo',
        prompt: 'Describe the image',
        totalMs: 2400,
        inferMs: 1800,
      );

      expect(
        payload['record_kind'],
        ImageCaptionPublishPayload.recordKindCaption,
      );
      expect(payload['caption'], 'a hand holding a smartphone');
      expect(payload['capture_timestamp_ms'], captureTs.millisecondsSinceEpoch);
      expect(payload['upload_timestamp_ms'], uploadTs.millisecondsSinceEpoch);
      expect(payload['device'], 'halo');
      expect(payload['prompt'], 'Describe the image');
      expect(payload['timing'], {'total_ms': 2400, 'infer_ms': 1800});
      expect(payload.containsKey('embedding_b64'), isFalse);
    });

    test('caption + embedding go out in ONE caption record', () {
      final b64 = ImageCaptionPublishPayload.encodeEmbeddingB64(const [
        1.0,
        2.0,
      ]);
      final payload = ImageCaptionPublishPayload.captionRecord(
        caption: 'a hand holding a smartphone',
        captureTimestamp: captureTs,
        uploadTimestamp: uploadTs,
        deviceLabel: 'halo',
        prompt: 'Describe the image',
        totalMs: 2400,
        inferMs: 1800,
        embeddingB64: b64,
        embeddingDim: 2,
        modelId: 'embedding-gemma',
      );

      expect(
        payload['record_kind'],
        ImageCaptionPublishPayload.recordKindCaption,
      );
      expect(payload['caption'], 'a hand holding a smartphone');
      expect(payload['prompt'], 'Describe the image');
      expect(payload['capture_timestamp_ms'], captureTs.millisecondsSinceEpoch);
      expect(payload['timing'], {'total_ms': 2400, 'infer_ms': 1800});
      expect(payload['embedding_b64'], b64);
      expect(
        payload['embedding_dtype'],
        ImageCaptionPublishPayload.embeddingDtype,
      );
      expect(payload['embedding_dim'], 2);
      expect(payload['model_id'], 'embedding-gemma');
    });

    test('embed failure path: caption record has no embedding fields', () {
      final payload = ImageCaptionPublishPayload.captionRecord(
        caption: 'a desk',
        captureTimestamp: captureTs,
        uploadTimestamp: uploadTs,
        deviceLabel: 'halo',
        prompt: 'Describe the image',
      );

      expect(
        payload['record_kind'],
        ImageCaptionPublishPayload.recordKindCaption,
      );
      expect(payload['caption'], 'a desk');
      for (final key in const [
        'embedding_b64',
        'embedding_dtype',
        'embedding_dim',
        'model_id',
        'timing',
      ]) {
        expect(payload.containsKey(key), isFalse, reason: key);
      }
    });

    test('only a 768-value embedding is accepted by Narrative', () {
      expect(ModelConstants.gemmaEmbedDim, 768);
      expect(ImageCaptionPublishPayload.isNarrativeEmbeddingDim(768), isTrue);
      expect(ImageCaptionPublishPayload.isNarrativeEmbeddingDim(767), isFalse);
      expect(ImageCaptionPublishPayload.isNarrativeEmbeddingDim(512), isFalse);
      expect(ImageCaptionPublishPayload.isNarrativeEmbeddingDim(0), isFalse);
    });

    test('encodeEmbeddingB64 writes float32 little-endian bytes', () {
      final b64 = ImageCaptionPublishPayload.encodeEmbeddingB64(const [
        1.0,
        2.0,
      ]);
      final bytes = base64Decode(b64);
      final floats = bytes.buffer.asByteData();
      expect(bytes.length, 8);
      expect(floats.getFloat32(0, Endian.little), 1.0);
      expect(floats.getFloat32(4, Endian.little), 2.0);
    });
  });
}
