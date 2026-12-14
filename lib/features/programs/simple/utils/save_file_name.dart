import 'dart:typed_data';

/// Pure helpers for Save to Device / share-sheet file names (no Flutter deps).
abstract final class SaveFileName {
  /// Strips path separators and empty names; defaults to `output`.
  static String sanitize(String raw) {
    final name = raw.trim().replaceAll(RegExp(r'[/\\]+'), '_');
    if (name.isEmpty || name == '.' || name == '..') {
      return 'output';
    }
    return name;
  }

  /// Ensures [name] has an extension from [format] or content sniffing.
  static String withExtension({
    required String name,
    required String format,
    required Uint8List bytes,
  }) {
    final safe = sanitize(name);
    final hasExt = RegExp(r'\.[A-Za-z0-9]{1,8}$').hasMatch(safe);
    if (hasExt) {
      return safe;
    }
    final ext = extensionForFormat(format) ?? guessExtension(bytes);
    return '$safe.$ext';
  }

  static String? extensionForFormat(String format) {
    switch (format.trim().toLowerCase()) {
      case 'jpeg':
      case 'jpg':
        return 'jpg';
      case 'png':
        return 'png';
      case 'wav':
        return 'wav';
      case 'txt':
        return 'txt';
      case 'json':
        return 'json';
      case 'bytes':
      default:
        return null;
    }
  }

  static String? mimeForFormat(String format) {
    switch (format.trim().toLowerCase()) {
      case 'jpeg':
      case 'jpg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'wav':
        return 'audio/wav';
      case 'txt':
        return 'text/plain';
      case 'json':
        return 'application/json';
      default:
        return null;
    }
  }

  static String guessExtension(Uint8List bytes) {
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return 'jpg';
    }
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'png';
    }
    if (bytes.length >= 12 &&
        bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46 &&
        bytes[8] == 0x57 &&
        bytes[9] == 0x41 &&
        bytes[10] == 0x56 &&
        bytes[11] == 0x45) {
      return 'wav';
    }
    if (bytes.isNotEmpty && _looksLikeUtf8Text(bytes)) {
      final asText = String.fromCharCodes(bytes.take(64));
      if (asText.trimLeft().startsWith('{') ||
          asText.trimLeft().startsWith('[')) {
        return 'json';
      }
      return 'txt';
    }
    return 'bin';
  }

  static String? mimeForExtension(String fileName) {
    final lower = fileName.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.png')) {
      return 'image/png';
    }
    if (lower.endsWith('.wav')) {
      return 'audio/wav';
    }
    if (lower.endsWith('.txt')) {
      return 'text/plain';
    }
    if (lower.endsWith('.json')) {
      return 'application/json';
    }
    return null;
  }

  static bool _looksLikeUtf8Text(Uint8List bytes) {
    final sample = bytes.length > 512 ? bytes.sublist(0, 512) : bytes;
    var printable = 0;
    for (final b in sample) {
      if (b == 9 || b == 10 || b == 13 || (b >= 32 && b < 127) || b >= 128) {
        printable++;
      }
    }
    return printable / sample.length >= 0.85;
  }
}
