import 'dart:convert';

import 'package:logging/logging.dart';

final _log = Logger('VersionSnapshot');

/// A single version snapshot decoded from the versionHistory JSON string.
class VersionSnapshot {
  final String tag;
  final String changelog;
  final DateTime? publishedAt;
  final Map<String, dynamic>? flnodesProject;

  const VersionSnapshot({
    required this.tag,
    required this.changelog,
    this.publishedAt,
    this.flnodesProject,
  });

  static VersionSnapshot? fromJson(String raw) {
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final tag = (m['tag'] as String?) ?? (m['version'] as String?) ?? '';
      return VersionSnapshot(
        tag: tag,
        changelog: (m['changelog'] as String?) ?? '',
        publishedAt: m['publishedAt'] != null
            ? DateTime.tryParse(m['publishedAt'] as String)
            : (m['releasedAt'] != null
                  ? DateTime.tryParse(m['releasedAt'] as String)
                  : null),
        flnodesProject: m['flnodesProject'] as Map<String, dynamic>?,
      );
    } catch (e) {
      // Fallback: treat raw as a plain version tag string (e.g. "1.0.0").
      // This handles versionHistory arrays that stored plain strings instead
      // of JSON objects — written by older publish flows.
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && !trimmed.startsWith('{')) {
        return VersionSnapshot(tag: trimmed, changelog: '');
      }
      _log.warning('VersionSnapshot.fromJson failed: $e');
      return null;
    }
  }
}
