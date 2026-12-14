import 'dart:typed_data';

/// Thrown when MiniApp STT audio exceeds the cloud upload limit.
class CloudSttTooLargeException implements Exception {
  const CloudSttTooLargeException(this.byteLength);

  final int byteLength;

  static const int maxBytes = 10 * 1024 * 1024;

  /// Preflight used by cloud STT before POST. Does not send the request.
  static void throwIfTooLarge(int byteLength) {
    if (byteLength > maxBytes) {
      throw CloudSttTooLargeException(byteLength);
    }
  }

  @override
  String toString() =>
      'Audio is too large for cloud speech recognition '
      '($byteLength bytes, max $maxBytes).';
}

class CloudSttResult {
  final String text;
  final String? language;
  final int? durationMs;
  final String? provider;
  final String? model;

  const CloudSttResult({
    required this.text,
    this.language,
    this.durationMs,
    this.provider,
    this.model,
  });

  factory CloudSttResult.fromJson(Map<String, dynamic> json) {
    return CloudSttResult(
      text: json['text']?.toString() ?? '',
      language: json['language']?.toString(),
      durationMs: _asInt(json['durationMs'] ?? json['duration_ms']),
      provider: json['provider']?.toString(),
      model: json['model']?.toString(),
    );
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return int.tryParse(value?.toString() ?? '');
  }
}

class CloudTtsResult {
  final Uint8List wavBytes;
  final int? durationMs;
  final String? language;
  final String? provider;
  final String? model;

  const CloudTtsResult({
    required this.wavBytes,
    this.durationMs,
    this.language,
    this.provider,
    this.model,
  });
}
