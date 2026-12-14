import 'dart:convert';
import 'dart:typed_data';

import 'package:noa/features/programs/simple/utils/node_result_media.dart';

enum NodeResultPreviewKind { image, audio, text, json }

/// What one step's result looks like on screen: a photo, audio, plain text or
/// a JSON reply. Shared by the guided editor's output strip and the run
/// popup, so a step reads the same in both places.
class NodeResultPreview {
  const NodeResultPreview._(
    this.kind, {
    this.image,
    this.audio,
    this.text,
    this.json,
  });

  final NodeResultPreviewKind kind;
  final Uint8List? image;
  final Uint8List? audio;
  final String? text;

  /// Raw JSON-like data (bytes already replaced by `<N bytes>`).
  final Object? json;

  /// Text form for copy / share: plain text, or indented JSON.
  String? get copyText {
    if (text != null) {
      return text;
    }
    if (json == null) {
      return null;
    }
    try {
      return const JsonEncoder.withIndent('  ').convert(json);
    } catch (_) {
      return json.toString();
    }
  }

  /// Null when there is nothing to show (no result, or empty text).
  static NodeResultPreview? from(dynamic result) {
    if (result == null) {
      return null;
    }
    final imageBytes = NodeResultMedia.extractImageBytes(result);
    if (imageBytes != null && imageBytes.isNotEmpty) {
      return NodeResultPreview._(
        NodeResultPreviewKind.image,
        image: imageBytes,
      );
    }

    if (result is String) {
      final text = result.trim();
      return text.isEmpty
          ? null
          : NodeResultPreview._(NodeResultPreviewKind.text, text: text);
    }

    if (result is Map) {
      final map = Map<String, dynamic>.from(result);
      final audio = NodeResultMedia.extractAudioBytes(map);
      if (audio != null && audio.isNotEmpty) {
        return NodeResultPreview._(NodeResultPreviewKind.audio, audio: audio);
      }
      final displayText = NodeResultMedia.extractDisplayText(map);
      if (displayText.isNotEmpty && !_isJsonEnvelope(map)) {
        return NodeResultPreview._(
          NodeResultPreviewKind.text,
          text: displayText,
        );
      }
      return NodeResultPreview._(
        NodeResultPreviewKind.json,
        json: _sanitizeForJson(map),
      );
    }

    if (result is List) {
      return NodeResultPreview._(
        NodeResultPreviewKind.json,
        json: _sanitizeForJson(result),
      );
    }

    return NodeResultPreview._(
      NodeResultPreviewKind.text,
      text: result.toString(),
    );
  }

  static bool _isJsonEnvelope(Map<String, dynamic> map) {
    return map.containsKey('body') ||
        map.containsKey('statusCode') ||
        map.containsKey('rawBody') ||
        map.containsKey('headers');
  }

  static dynamic _sanitizeForJson(dynamic value) {
    if (value is Uint8List) {
      return '<${value.length} bytes>';
    }
    if (value is List<int>) {
      return '<${value.length} bytes>';
    }
    if (value is Map) {
      return value.map((k, v) => MapEntry(k.toString(), _sanitizeForJson(v)));
    }
    if (value is List) {
      return value.map(_sanitizeForJson).toList();
    }
    return value;
  }
}
