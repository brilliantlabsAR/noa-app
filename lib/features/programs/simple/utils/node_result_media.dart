import 'dart:convert';
import 'dart:typed_data';

import 'package:noa/features/programs/simple/constants/node_output_keys.dart';

/// Shared helpers for reading image/text payloads from node execution results.
class NodeResultMedia {
  NodeResultMedia._();

  /// True when [value] is a corrupted `List.toString()` path (`"[82, 73, …]"`).
  static bool isSerializedByteListPath(String? value) {
    if (value == null || value.length < 4) {
      return false;
    }
    final trimmed = value.trim();
    return trimmed.startsWith('[') &&
        trimmed.endsWith(']') &&
        trimmed.contains(',');
  }

  /// Shortest plain base64 string treated as media. Text, URLs and ids have
  /// spaces or punctuation, so a run this long of base64 characters is data.
  static const int encodedMediaMinChars = 1024;

  static final RegExp _base64Body = RegExp(r'^[A-Za-z0-9+/=_\-\r\n]+$');

  /// True when [value] is media encoded as text: a `data:…;base64,` URI or a
  /// long base64 string. It must not reach a cloud step as context.
  static bool looksLikeEncodedMedia(String value) {
    if (value.startsWith('data:') && value.contains(';base64,')) {
      return true;
    }
    if (value.length < encodedMediaMinChars) {
      return false;
    }
    return _base64Body.hasMatch(value);
  }

  /// Resolves a node config slot after [_applyTemplates].
  ///
  /// Slots may already hold [Uint8List]/[List]/[Map] (type-preserving templates)
  /// or still be a context key / dot-path string. Never call [Object.toString]
  /// on binary values — that produces unusable `"[82, 73, …]"` paths.
  static dynamic resolveConfigSlot(
    dynamic slotRaw,
    Map<String, dynamic> context, {
    dynamic Function(String path, Map<String, dynamic> ctx)? lookupPath,
  }) {
    if (slotRaw == null) {
      return null;
    }
    if (slotRaw is Uint8List) {
      return slotRaw;
    }
    if (slotRaw is List) {
      if (slotRaw.isEmpty) {
        return null;
      }
      return Uint8List.fromList(slotRaw.whereType<int>().toList());
    }
    if (slotRaw is Map) {
      return slotRaw;
    }
    if (slotRaw is! String) {
      return slotRaw;
    }

    final path = slotRaw.trim();
    if (path.isEmpty || isSerializedByteListPath(path)) {
      return null;
    }
    if (context.containsKey(path)) {
      return context[path];
    }
    return lookupPath?.call(path, context);
  }

  /// Attachment field name for cloud multipart maps when [slot] is not a string key.
  static String attachmentKeyForSlot(dynamic slot, String defaultKey) {
    if (slot is String &&
        slot.isNotEmpty &&
        !slot.contains('{{') &&
        !isSerializedByteListPath(slot)) {
      return slot;
    }
    return defaultKey;
  }

  /// True when [map] looks like a persisted node-execution API document
  /// (id, programId, nodeId, …) rather than user-facing content.
  static bool isExecutionEnvelope(Map<dynamic, dynamic> map) {
    if (map.containsKey('nodeId') && map.containsKey('programId')) {
      return true;
    }
    if (map.containsKey('id') &&
        map.containsKey('userId') &&
        map.containsKey('programId')) {
      return true;
    }
    return false;
  }

  /// Unwraps cloud `POST /nodes/{id}/` responses into a flat map downstream
  /// nodes can consume (`imageBytes`, `data`, `text`, nested `output`, …).
  static Map<String, dynamic> unwrapCloudResult(
    Map<String, dynamic> result, {
    bool extractTextAliases = false,
  }) {
    final payloadMap = _payloadMapFromResult(result);
    final imageBytes =
        extractImageBytes(payloadMap) ?? extractImageBytes(result);

    final out = <String, dynamic>{
      'output': payloadMap,
      ...payloadMap,
      if (imageBytes != null) ...{
        NodeOutputKeys.imageBytes: imageBytes,
        NodeOutputKeys.editedImage: imageBytes,
      },
    };

    if (extractTextAliases) {
      var text = extractDisplayText(payloadMap);
      if (text.isEmpty) {
        text = extractDisplayText(result);
      }
      out['data'] = text;
      out['text'] = text;
      out['raw'] = result;
    }

    return out;
  }

  static Map<String, dynamic> _payloadMapFromResult(
    Map<String, dynamic> result,
  ) {
    dynamic payload;

    if (result['success'] == true && result['output'] != null) {
      payload = result['output'];
    } else {
      payload = result['output'] ?? result['result'] ?? result['response'];
      if (payload == null && result['data'] is Map) {
        payload = result['data'];
      }
    }

    if (payload is String && payload.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(payload);
        if (decoded is Map) {
          payload = decoded;
        }
      } catch (_) {}
    }

    if (payload is Map) {
      var map = Map<String, dynamic>.from(payload);
      if (isExecutionEnvelope(map) &&
          map['output'] is Map &&
          (map['imageBytes'] == null &&
              map[NodeOutputKeys.editedImage] == null &&
              map['edited_image'] == null)) {
        map = Map<String, dynamic>.from(map['output'] as Map);
      }
      _decodeMediaFieldsInPlace(map);
      return map;
    }

    if (payload != null) {
      return <String, dynamic>{'value': payload};
    }

    _decodeMediaFieldsInPlace(result);
    return Map<String, dynamic>.from(result);
  }

  static void _decodeMediaFieldsInPlace(Map<String, dynamic> map) {
    final image = _decodeBytes(
      map[NodeOutputKeys.imageBytes] ?? map[NodeOutputKeys.editedImage],
    );
    if (image != null) {
      map[NodeOutputKeys.imageBytes] = image;
      map[NodeOutputKeys.editedImage] = image;
    }
    final audio = _decodeBytes(map[NodeOutputKeys.audioBytes]);
    if (audio != null) {
      map[NodeOutputKeys.audioBytes] = audio;
    }
  }

  static Uint8List? extractImageBytes(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is String && isSerializedByteListPath(value)) {
      return null;
    }
    if (value is Uint8List) {
      return looksLikeImageBytes(value) ? value : null;
    }
    if (value is List && value.isNotEmpty) {
      final bytes = Uint8List.fromList(value.whereType<int>().toList());
      return looksLikeImageBytes(bytes) ? bytes : null;
    }
    if (value is String && value.isNotEmpty) {
      return _decodeBytes(value);
    }
    if (value is! Map) {
      return null;
    }

    final map = value;

    for (final key in [
      NodeOutputKeys.imageBytes,
      NodeOutputKeys.editedImage,
      'image',
    ]) {
      final direct = extractImageBytes(map[key]);
      if (direct != null) {
        return direct;
      }
    }

    for (final key in ['output', 'result', 'response', 'data']) {
      final nested = map[key];
      if (nested != null && nested != map) {
        final fromNested = extractImageBytes(nested);
        if (fromNested != null) {
          return fromNested;
        }
      }
    }

    return null;
  }

  /// True when [bytes] are non-empty and not a still-image payload mis-tagged as audio.
  static bool hasPlayableAudioBytes(Uint8List? bytes) {
    if (bytes == null || bytes.isEmpty) {
      return false;
    }
    return !looksLikeImageBytes(bytes);
  }

  static Uint8List? extractAudioBytes(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is String && isSerializedByteListPath(value)) {
      return null;
    }
    if (value is Uint8List) {
      return hasPlayableAudioBytes(value) ? value : null;
    }
    if (value is List && value.isNotEmpty) {
      final bytes = Uint8List.fromList(value.whereType<int>().toList());
      return hasPlayableAudioBytes(bytes) ? bytes : null;
    }
    if (value is String && value.isNotEmpty) {
      return _decodeBytes(value);
    }
    if (value is! Map) {
      return null;
    }

    final map = value;

    for (final key in [NodeOutputKeys.audioBytes, 'audio', 'recordedAudio']) {
      final direct = extractAudioBytes(map[key]);
      if (direct != null) {
        return direct;
      }
    }

    for (final key in ['output', 'result', 'response', 'data']) {
      final nested = map[key];
      if (nested != null && nested != map) {
        final fromNested = extractAudioBytes(nested);
        if (fromNested != null) {
          return fromNested;
        }
      }
    }

    return null;
  }

  /// Resolves a slot (template, context key, or raw value) to image bytes.
  static Uint8List? resolveImageSlot(
    dynamic slotRaw,
    Map<String, dynamic> context, {
    dynamic Function(String path, Map<String, dynamic> ctx)? lookupPath,
  }) {
    final resolved = resolveConfigSlot(
      slotRaw,
      context,
      lookupPath: lookupPath,
    );
    return extractImageBytes(resolved);
  }

  /// Resolves a slot (template, context key, or raw value) to audio bytes.
  static Uint8List? resolveAudioSlot(
    dynamic slotRaw,
    Map<String, dynamic> context, {
    dynamic Function(String path, Map<String, dynamic> ctx)? lookupPath,
  }) {
    final resolved = resolveConfigSlot(
      slotRaw,
      context,
      lookupPath: lookupPath,
    );
    return extractAudioBytes(resolved);
  }

  /// True when [bytes] begin with a known still-image container signature.
  static bool looksLikeImageBytes(Uint8List bytes) {
    if (bytes.length < 3) {
      return false;
    }
    // JPEG
    if (bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) {
      return true;
    }
    // PNG
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return true;
    }
    // GIF
    if (bytes.length >= 4 &&
        bytes[0] == 0x47 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x38) {
      return true;
    }
    // WebP (RIFF....WEBP) — distinct from WAV (RIFF....WAVE)
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x45 &&
        bytes[10] == 0x42 &&
        bytes[11] == 0x50) {
      return true;
    }
    // BMP
    if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) {
      return true;
    }
    return false;
  }

  /// Latest image from runtime wire keys (`__wired_*`, `__implicit_img_*`).
  static Uint8List? findLatestWiredImageBytes(Map<String, dynamic> context) {
    Uint8List? latest;
    for (final entry in context.entries) {
      final key = entry.key;
      if (key.startsWith('__implicit_audio_')) {
        continue;
      }
      if (!key.startsWith('__wired_') && !key.startsWith('__implicit_img_')) {
        continue;
      }
      final bytes = extractImageBytes(entry.value);
      if (bytes != null) {
        latest = bytes;
      }
    }
    return latest;
  }

  /// Latest audio from runtime wire keys (`__wired_*`, `__implicit_audio_*`).
  static Uint8List? findLatestWiredAudioBytes(Map<String, dynamic> context) {
    Uint8List? latest;
    for (final entry in context.entries) {
      final key = entry.key;
      if (key.startsWith('__implicit_img_')) {
        continue;
      }
      if (!key.startsWith('__wired_') && !key.startsWith('__implicit_audio_')) {
        continue;
      }
      final bytes = extractAudioBytes(entry.value);
      if (bytes != null) {
        latest = bytes;
      }
    }
    return latest;
  }

  /// Builds the preferred downstream template for a binary output field.
  static String binarySlotTemplate({
    required String outputKey,
    String? saveAs,
  }) {
    if (saveAs != null && saveAs.isNotEmpty) {
      if (saveAs == outputKey) {
        return '{{$saveAs}}';
      }
      return '{{$saveAs.$outputKey}}';
    }
    return '{{$outputKey}}';
  }

  /// Machine-readable reason on a failed cloud node result: top-level
  /// `errorCode`, else `metadata.code`. Null when neither is set.
  static String? failureCode(dynamic value) {
    if (value is! Map) {
      return null;
    }
    final top = value['errorCode']?.toString().trim() ?? '';
    if (top.isNotEmpty) {
      return top;
    }
    final metadata = value['metadata'];
    final nested = metadata is Map
        ? metadata['code']?.toString().trim() ?? ''
        : '';
    return nested.isNotEmpty ? nested : null;
  }

  /// True when [value] is a failed upstream node execution envelope.
  static bool isFailedNodeResult(dynamic value) {
    if (value is! Map) {
      return false;
    }
    if (value['ok'] == false || value['success'] == false) {
      return true;
    }
    final status = value['status']?.toString();
    return status == 'error' || status == 'failed';
  }

  /// True when [map] is a node status result (`warning` / `skipped` /
  /// `error` / `failed`) whose `message` is diagnostic, not output text.
  static bool isDiagnosticStatusResult(Map<dynamic, dynamic> map) {
    final status = map['status']?.toString();
    return status == 'warning' ||
        status == 'skipped' ||
        status == 'error' ||
        status == 'failed';
  }

  /// Compact text snapshot for cloud AI context (avoids huge JSON blobs).
  static Map<String, dynamic>? slimTextResultForCloud(dynamic value) {
    if (value == null || isFailedNodeResult(value)) {
      return null;
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) {
        return null;
      }
      return <String, dynamic>{
        'text': trimmed,
        'data': trimmed,
        'output': <String, dynamic>{'text': trimmed},
      };
    }
    if (value is! Map) {
      return null;
    }

    final map = Map<String, dynamic>.from(value);
    var text = extractDisplayText(map);
    if (text.isEmpty && map['narrative'] is String) {
      text = (map['narrative'] as String).trim();
    }
    if (text.isEmpty) {
      return null;
    }

    return <String, dynamic>{
      'text': text,
      'data': text,
      'narrative': text,
      'output': <String, dynamic>{'text': text},
    };
  }

  /// String form for `{{template}}` interpolation — never uses Dart [Map.toString].
  static String formatForTemplateInterpolation(dynamic value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      return value;
    }
    final display = extractDisplayText(value);
    if (display.isNotEmpty) {
      return display;
    }
    if (value is Map || value is List) {
      try {
        return jsonEncode(value);
      } catch (_) {
        return value.toString();
      }
    }
    return value.toString();
  }

  /// Human-readable text for TTS / display — never serializes API envelopes.
  static String extractDisplayText(dynamic value) {
    if (value == null) {
      return '';
    }
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          final decoded = jsonDecode(trimmed);
          final inner = extractDisplayText(decoded);
          if (inner.isNotEmpty) {
            return inner;
          }
        } catch (_) {}
      }
      return trimmed;
    }
    if (value is! Map) {
      return '';
    }

    final map = value;
    if (isExecutionEnvelope(map)) {
      for (final key in ['output', 'result', 'response', 'data']) {
        final nested = map[key];
        if (nested != null && nested != map) {
          final text = extractDisplayText(nested);
          if (text.isNotEmpty) {
            return text;
          }
        }
      }
      return '';
    }

    // A node's own warning/skipped/error `message` is diagnostic, not output
    // text — never wire it downstream (e.g. TTS speaking "No media found").
    final skipMessage = isDiagnosticStatusResult(map);

    for (final key in const [
      'data',
      'text',
      'title',
      'summary',
      'answer',
      'message',
      'content',
      'description',
      'formatted_response',
      'narrative',
      'body',
      'noaResult',
      'noa_result',
      'text_response',
    ]) {
      if (skipMessage && key == 'message') {
        continue;
      }
      final v = map[key];
      if (v is String && v.trim().isNotEmpty) {
        return v.trim();
      }
      if (v is Map) {
        final nested = extractDisplayText(v);
        if (nested.isNotEmpty) {
          return nested;
        }
      }
    }

    if (extractImageBytes(map) != null) {
      return '';
    }

    for (final key in ['output', 'result', 'response']) {
      final nested = map[key];
      if (nested != null && nested != map) {
        final text = extractDisplayText(nested);
        if (text.isNotEmpty) {
          return text;
        }
      }
    }

    return '';
  }

  /// Scans [context] values (newest last) for the latest image bytes.
  static Uint8List? findLatestImageBytes(Map<String, dynamic> context) {
    Uint8List? latest;
    for (final entry in context.entries) {
      if (entry.key.startsWith('__implicit_audio_') ||
          entry.key == 'audioBytes') {
        continue;
      }
      final bytes = extractImageBytes(entry.value);
      if (bytes != null) {
        latest = bytes;
      }
    }
    return latest;
  }

  /// Scans [context] values (newest last) for the latest audio bytes.
  static Uint8List? findLatestAudioBytes(Map<String, dynamic> context) {
    Uint8List? latest;
    for (final value in context.values) {
      final bytes = extractAudioBytes(value);
      if (bytes != null) {
        latest = bytes;
      }
    }
    return latest;
  }

  /// Human-readable text for Play Media dialogs and inline previews.
  static String? extractPlayMediaDisplayText(Map<dynamic, dynamic> result) {
    for (final key in const [
      'text',
      'narrative',
      'data',
      'output',
      'summary',
    ]) {
      final value = result[key];
      if (value == null) {
        continue;
      }
      final extracted = extractDisplayText(value);
      if (extracted.isNotEmpty) {
        return extracted;
      }
    }
    final fallback = extractDisplayText(result);
    return fallback.isEmpty ? null : fallback;
  }

  static Uint8List? _decodeBytes(dynamic v) {
    if (v is Uint8List) {
      return v;
    }
    if (v is List) {
      try {
        return Uint8List.fromList(v.whereType<int>().toList());
      } catch (_) {
        return null;
      }
    }
    if (v is! String || v.trim().isEmpty) {
      return null;
    }
    try {
      var b64 = v.trim();
      if (b64.startsWith('data:')) {
        b64 = b64.split(',').last;
      }
      return base64Decode(b64);
    } catch (_) {
      return null;
    }
  }
}
