import 'dart:convert';
import 'dart:typed_data';

/// Truncates binary / base64 payloads in log output only (never mutates runtime data).
abstract final class LogPayloadSanitizer {
  LogPayloadSanitizer._();

  static const int maxStringPreview = 48;
  static const int maxGenericStringLen = 600;
  static const int maxListPreview = 64;
  static const int maxDepth = 8;

  /// Map keys whose values are usually image/audio blobs in API or node results.
  static const Set<String> binaryKeys = {
    'imagebytes',
    'editedimage',
    'edited_image',
    'audiobytes',
    'audiobase64',
    'imagebase64',
    'image',
    'thumbnail',
    'attachment',
    'file',
    'content',
  };

  /// Map keys whose values must never appear in logs (API keys, secrets).
  static const Set<String> secretKeys = {
    'realtimeapikey',
    'realtime_api_key',
    // App Store signed transaction (JWS).
    'signed_transaction',
  };

  /// Recursively replaces binary payloads with short placeholders for logging.
  static Object? sanitize(Object? value, {String? key, int depth = 0}) {
    if (value == null) {
      return null;
    }
    if (depth > maxDepth) {
      return '…';
    }

    final keyLower = key?.toLowerCase();

    if (value is Uint8List) {
      return '<bytes ${_formatByteCount(value.length)}>';
    }

    if (value is num || value is bool) {
      return value;
    }

    if (value is String) {
      return _sanitizeString(value, key: key, keyLower: keyLower);
    }

    if (value is List) {
      if (_isIntByteList(value)) {
        return '<int-list len=${value.length}>';
      }
      if (keyLower != null && binaryKeys.contains(keyLower)) {
        return '<list len=${value.length}>';
      }
      return value
          .map((e) => sanitize(e, depth: depth + 1))
          .toList(growable: false);
    }

    if (value is Map) {
      final out = <String, Object?>{};
      value.forEach((k, v) {
        out[k.toString()] = sanitize(v, key: k.toString(), depth: depth + 1);
      });
      return out;
    }

    return value.toString();
  }

  /// Sanitizes JSON-like debug text (e.g. Dio logger) before printing.
  static String truncateText(String text, {int maxTotal = 12000}) {
    if (text.isEmpty) {
      return text;
    }

    var body = text;
    try {
      final decoded = jsonDecode(text);
      final sanitized = sanitize(decoded);
      body = const JsonEncoder.withIndent('  ').convert(sanitized);
    } on Object {
      body = _regexTruncateBinaryFields(text);
    }

    if (body.length <= maxTotal) {
      return body;
    }
    return '${body.substring(0, maxTotal)}… (truncated, ${body.length - maxTotal} more chars)';
  }

  static String _sanitizeString(String value, {String? key, String? keyLower}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return value;
    }

    if (keyLower != null && secretKeys.contains(keyLower)) {
      return '<redacted len=${value.length}>';
    }
    if (_looksLikeVoiceProviderApiKey(trimmed)) {
      return '<redacted api-key len=${value.length}>';
    }

    final isBinaryKey = keyLower != null && binaryKeys.contains(keyLower);
    if (isBinaryKey) {
      return '<${key ?? keyLower} len=${value.length}>';
    }
    if (trimmed.length > maxGenericStringLen || _looksLikeBase64Blob(trimmed)) {
      return _stringPlaceholder(trimmed, label: 'str');
    }
    return value;
  }

  static String _stringPlaceholder(String value, {required String label}) {
    final head = value.length <= maxStringPreview
        ? value
        : value.substring(0, maxStringPreview);
    return '<$label len=${value.length} head="${_escapePreview(head)}">';
  }

  static String _escapePreview(String value) {
    return value.replaceAll('\n', r'\n').replaceAll('"', r'\"');
  }

  static bool _isIntByteList(List<dynamic> value) {
    if (value.isEmpty || value.length <= maxListPreview) {
      return false;
    }
    return value.first is int;
  }

  static bool _looksLikeBase64Blob(String value) {
    if (value.length < 256) {
      return false;
    }
    final sample = value.substring(0, 256);
    if (sample.startsWith('data:')) {
      return true;
    }
    return RegExp(r'^[A-Za-z0-9+/=\s_-]+$').hasMatch(sample);
  }

  /// OpenAI `sk-…` and Gemini `AIza…` / `AQ.…` BYOK keys — redact even
  /// without field name.
  static bool _looksLikeVoiceProviderApiKey(String value) {
    if ((value.startsWith('sk-') || value.startsWith('AQ.')) &&
        value.length >= 20) {
      return true;
    }
    return RegExp(r'^AIza[A-Za-z0-9_-]{35}$').hasMatch(value);
  }

  static String _formatByteCount(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
    if (bytes >= 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)}KB';
    }
    return '${bytes}B';
  }

  /// Fallback when [text] is not valid JSON (pretty-printed HTTP logs, etc.).
  static String _regexTruncateBinaryFields(String text) {
    var out = text;
    for (final field in secretKeys) {
      final pattern = RegExp(
        '"($field)"\\s*:\\s*"([^"]*)"',
        caseSensitive: false,
      );
      out = out.replaceAllMapped(pattern, (match) {
        final jsonField = match.group(1)!;
        final raw = match.group(2)!;
        if (raw.isEmpty) {
          return match.group(0)!;
        }
        return '"$jsonField": "<redacted len=${raw.length}>"';
      });
    }
    for (final field in binaryKeys) {
      final pattern = RegExp(
        '"($field)"\\s*:\\s*"([^"]{${maxStringPreview + 1},})"',
        caseSensitive: false,
        dotAll: true,
      );
      out = out.replaceAllMapped(pattern, (match) {
        final jsonField = match.group(1)!;
        final raw = match.group(2)!;
        return '"$jsonField": "<$jsonField len=${raw.length}>"';
      });
    }
    return out;
  }

  /// Email for a log line: first letter and domain only (`l***@example.com`).
  static String maskEmail(String email) {
    final trimmed = email.trim();
    final at = trimmed.lastIndexOf('@');
    if (at < 1) {
      return '***';
    }
    return '${trimmed[0]}***${trimmed.substring(at)}';
  }
}
