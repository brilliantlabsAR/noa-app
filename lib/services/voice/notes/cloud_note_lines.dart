import 'dart:convert';

import 'package:flutter/foundation.dart';

/// One speaker's words in a live cloud note. [speaker] is the agent's number
/// for the voice (`spk_N` → N), or null while it does not know yet.
@immutable
class CloudNoteLine {
  const CloudNoteLine({
    required this.speaker,
    required this.text,
    required this.startMs,
    required this.endMs,
  });

  final int? speaker;
  final String text;

  /// Ms since the agent began hearing the note.
  final int startMs;
  final int endMs;

  static CloudNoteLine? _fromJson(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final text = raw['text']?.toString().trim() ?? '';
    if (text.isEmpty) {
      return null;
    }
    final speaker = raw['speaker'];
    final startMs = (raw['start_ms'] as num?)?.toInt() ?? 0;
    return CloudNoteLine(
      speaker: speaker is String && speaker.startsWith('spk_')
          ? int.tryParse(speaker.substring(4))
          : null,
      text: text,
      startMs: startMs,
      endMs: (raw['end_ms'] as num?)?.toInt() ?? startMs,
    );
  }

  static List<CloudNoteLine> _list(Object? raw) => [
    if (raw is List)
      for (final entry in raw) ?_fromJson(entry),
  ];
}

/// One message on the `noa.note_transcript` topic.
@immutable
class CloudNoteMessage {
  const CloudNoteMessage({
    required this.noteId,
    this.finals = const [],
    this.interim = const [],
    this.endedReason,
  });

  static const String topic = 'noa.note_transcript';

  final String noteId;

  /// New lines that never change: append them.
  final List<CloudNoteLine> finals;

  /// Everything heard after the last final line; replaces the previous list.
  final List<CloudNoteLine> interim;

  /// Set on the last message: `completed`, `failed` or `quota_exceeded`.
  final String? endedReason;

  /// Null for a message this app does not know.
  static CloudNoteMessage? parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return null;
    }
    final noteId = decoded['note_id'];
    if (noteId is! String) {
      return null;
    }
    return switch (decoded['type']) {
      'lines' => CloudNoteMessage(
        noteId: noteId,
        finals: CloudNoteLine._list(decoded['final']),
        interim: CloudNoteLine._list(decoded['interim']),
      ),
      'ended' => CloudNoteMessage(
        noteId: noteId,
        endedReason: decoded['reason']?.toString() ?? 'completed',
      ),
      _ => null,
    };
  }
}
