/// Parses miniapp job `payload` objects from `GET/POST /api/programs/requests/`.
abstract final class MiniappJobPayload {
  static String description(dynamic payload) {
    if (payload is Map) {
      final map = payload.cast<String, dynamic>();
      final desc = map['description']?.toString().trim() ?? '';
      if (desc.isNotEmpty) {
        return desc;
      }
      return map['programName']?.toString().trim() ?? '';
    }
    if (payload is String) {
      return payload.trim();
    }
    return '';
  }

  static String programId(dynamic payload) {
    if (payload is Map) {
      return payload['programId']?.toString() ?? '';
    }
    return '';
  }

  /// Short label for POST `programName` (max 128 per backend).
  static String programNameFromDescription(String description) {
    final line = description.split('\n').first.trim();
    if (line.isEmpty) {
      return 'New app';
    }
    if (line.length <= 128) {
      return line;
    }
    return line.substring(0, 128);
  }
}
