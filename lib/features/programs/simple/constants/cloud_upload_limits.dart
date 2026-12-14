import 'package:noa/core/api/api_response.dart';

/// Size limits for media sent with a cloud mini-app step
/// (`POST /api/programs/{id}/nodes/{node_id}/execute/`).
///
/// They match the server's limits (noaapi#642). Checking them before the
/// request turns an oversized photo or recording into a clear message instead
/// of a rejected request and a generic failure.
abstract final class CloudUploadLimits {
  /// Whole request body the server accepts.
  static const int maxRequestBytes = 4 * 1024 * 1024;

  /// One photo attached to a step, before base64.
  static const int maxImageBytes = 2621440; // 2.5 MiB

  /// Room left in the body for the step's config, context and prompts.
  static const int _bodyReserveBytes = 256 * 1024;

  /// Base64 characters all attachments together may take.
  static const int maxAttachmentChars = maxRequestBytes - _bodyReserveBytes;

  /// A user-facing message when [attachments] would not fit, else null.
  ///
  /// [attachments] holds base64 strings (images may carry a `data:` prefix).
  /// [imageKey] is the photo's attachment key; any other entry is a recording.
  static String? tooLargeMessage(
    String stepLabel,
    Map<String, dynamic>? attachments, {
    String? imageKey,
  }) {
    if (attachments == null || attachments.isEmpty) {
      return null;
    }
    var totalChars = 0;
    var hasAudio = false;
    for (final entry in attachments.entries) {
      final value = entry.value;
      if (value is! String) {
        continue;
      }
      totalChars += value.length;
      if (!_isImage(entry.key, value, imageKey)) {
        hasAudio = true;
        continue;
      }
      final rawBytes = _rawBytes(value);
      if (rawBytes > maxImageBytes) {
        return '$stepLabel — This photo is too large to send '
            '(${_mb(rawBytes)} MB, max ${_mb(maxImageBytes)} MB). '
            'Use a smaller photo.';
      }
    }
    if (totalChars <= maxAttachmentChars) {
      return null;
    }
    return hasAudio
        ? '$stepLabel — This recording is too long to send. '
              'Use a shorter Record Duration.'
        : '$stepLabel — These photos are too large to send together. '
              'Use smaller photos.';
  }

  /// True when the server refused the request as too large (HTTP 413, from
  /// the ingress or the API's `request_too_large`).
  static bool isTooLargeError(Object? error) {
    if (error is! ApiException) {
      return false;
    }
    return error.statusCode == 413 || error.errorCode == 'request_too_large';
  }

  /// User-facing message after the server refused [attachments] as too large.
  static String rejectedMessage(
    String stepLabel,
    Map<String, dynamic>? attachments, {
    String? imageKey,
  }) {
    final hasAudio =
        attachments?.entries.any((e) => !_isImage(e.key, e.value, imageKey)) ??
        false;
    return hasAudio
        ? '$stepLabel — This recording is too long to send. '
              'Use a shorter Record Duration.'
        : '$stepLabel — This photo is too large to send. '
              'Use a smaller photo.';
  }

  static bool _isImage(String key, Object? value, String? imageKey) {
    return key == imageKey ||
        key.toLowerCase().contains('image') ||
        (value is String && value.startsWith('data:image'));
  }

  static int _rawBytes(String base64Value) {
    final comma = base64Value.indexOf(',');
    final payload = base64Value.startsWith('data:') && comma >= 0
        ? base64Value.substring(comma + 1)
        : base64Value;
    return payload.length * 3 ~/ 4;
  }

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);
}
