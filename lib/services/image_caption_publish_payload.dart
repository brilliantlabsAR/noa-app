import 'dart:convert';
import 'dart:typed_data';

import 'package:noa/features/ai_models/models/model_constants.dart';

/// JSON maps for `user_image_caption` LiveKit text streams.
///
/// One record per frame: caption text plus, when Embedding Gemma produced a
/// usable vector, the embedding fields in the same map. Narrative embeds
/// server-side when the embedding fields are absent.
abstract final class ImageCaptionPublishPayload {
  static const String recordKindCaption = 'caption';
  static const String embeddingDtype = 'float32';

  /// Narrative only accepts exactly [ModelConstants.gemmaEmbedDim] float32
  /// values; anything else must go out caption-only.
  static bool isNarrativeEmbeddingDim(int dim) =>
      dim == ModelConstants.gemmaEmbedDim;

  /// [embeddingB64], [embeddingDim] and [modelId] must be passed together;
  /// when [embeddingB64] is null the record carries no embedding fields.
  static Map<String, dynamic> captionRecord({
    required String caption,
    required DateTime captureTimestamp,
    required DateTime uploadTimestamp,
    required String deviceLabel,
    required String prompt,
    int? totalMs,
    int? inferMs,
    double? ttftSeconds,
    double? tokensPerSecond,
    String? embeddingB64,
    int? embeddingDim,
    String? modelId,
  }) {
    return <String, dynamic>{
      'record_kind': recordKindCaption,
      'capture_timestamp_ms': captureTimestamp.millisecondsSinceEpoch,
      'upload_timestamp_ms': uploadTimestamp.millisecondsSinceEpoch,
      'device': deviceLabel,
      'prompt': prompt,
      'caption': caption,
      if (totalMs != null || inferMs != null)
        'timing': _timing(
          totalMs: totalMs,
          inferMs: inferMs,
          ttftSeconds: ttftSeconds,
          tokensPerSecond: tokensPerSecond,
        ),
      if (embeddingB64 != null) ...<String, dynamic>{
        'embedding_b64': embeddingB64,
        'embedding_dtype': embeddingDtype,
        'embedding_dim': embeddingDim,
        'model_id': modelId,
      },
    };
  }

  static String encodeEmbeddingB64(List<double> embedding) {
    return base64Encode(embeddingWireBytes(embedding));
  }

  /// The exact float32 bytes that [encodeEmbeddingB64] base64-encodes, so a
  /// checksum computed here matches what the receiver decodes.
  static Uint8List embeddingWireBytes(List<double> embedding) {
    final f32 = Float32List.fromList(embedding);
    return f32.buffer.asUint8List();
  }

  static Map<String, dynamic> _timing({
    int? totalMs,
    int? inferMs,
    double? ttftSeconds,
    double? tokensPerSecond,
  }) {
    return <String, dynamic>{
      'total_ms': ?totalMs,
      'infer_ms': ?inferMs,
      if (ttftSeconds != null) 'ttft_ms': (ttftSeconds * 1000).round(),
      'tokens_per_second': ?tokensPerSecond,
    };
  }
}
