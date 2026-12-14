import 'dart:convert';

/// Decodes API `versionHistory` (objects or legacy strings) into
/// [VersionSnapshot]-compatible JSON strings for the store version picker.
List<String> parseVersionHistoryFromApi(dynamic raw) {
  if (raw == null) {
    return const [];
  }
  if (raw is! List) {
    return const [];
  }

  final out = <String>[];
  for (final item in raw) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty) {
        out.add(trimmed);
      }
      continue;
    }
    if (item is Map) {
      final map = Map<String, dynamic>.from(item);
      final tag = map['tag']?.toString() ?? map['version']?.toString() ?? '';
      if (tag.isEmpty) {
        continue;
      }
      final publishedAt =
          map['publishedAt']?.toString() ?? map['releasedAt']?.toString();
      final changelog = map['changelog']?.toString() ?? '';
      out.add(
        jsonEncode({
          'tag': tag,
          if (changelog.isNotEmpty) 'changelog': changelog,
          if (publishedAt != null && publishedAt.isNotEmpty)
            'publishedAt': publishedAt,
        }),
      );
    }
  }
  return out;
}
