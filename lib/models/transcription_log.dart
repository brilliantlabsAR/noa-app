import 'dart:convert';

class TranscriptionChunk {
  final int tMs; // milliseconds since session start
  final String from; // 'user' | 'agent'
  final String text;

  TranscriptionChunk({
    required this.tMs,
    required this.from,
    required this.text,
  });

  Map<String, dynamic> toJson() => {'t': tMs, 'from': from, 'text': text};

  static TranscriptionChunk fromJson(Map<String, dynamic> json) =>
      TranscriptionChunk(
        tMs: json['t'] as int,
        from: json['from'] as String,
        text: json['text'] as String,
      );
}

class SessionLog {
  final String id; // e.g., ISO8601 or nano timestamp
  final DateTime startedAt;
  final DateTime? endedAt;
  final String? agentId;
  final String? deviceId;
  final List<TranscriptionChunk> chunks;
  final String? summary;

  SessionLog({
    required this.id,
    required this.startedAt,
    this.endedAt,
    this.agentId,
    this.deviceId,
    List<TranscriptionChunk>? chunks,
    this.summary,
  }) : chunks = chunks ?? <TranscriptionChunk>[];

  SessionLog copyWith({
    DateTime? startedAt,
    DateTime? endedAt,
    String? agentId,
    String? deviceId,
    List<TranscriptionChunk>? chunks,
    String? summary,
  }) => SessionLog(
    id: id,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt ?? this.endedAt,
    agentId: agentId ?? this.agentId,
    deviceId: deviceId ?? this.deviceId,
    chunks: chunks ?? List<TranscriptionChunk>.from(this.chunks),
    summary: summary ?? this.summary,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'startedAt': startedAt.toIso8601String(),
    'endedAt': endedAt?.toIso8601String(),
    'agentId': agentId,
    'deviceId': deviceId,
    'summary': summary,
    'chunks': chunks.map((c) => c.toJson()).toList(),
  };

  static SessionLog fromJson(Map<String, dynamic> json) => SessionLog(
    id: json['id'] as String,
    startedAt: DateTime.parse(json['startedAt'] as String),
    endedAt: json['endedAt'] != null
        ? DateTime.parse(json['endedAt'] as String)
        : null,
    agentId: json['agentId'] as String?,
    deviceId: json['deviceId'] as String?,
    chunks: ((json['chunks'] as List?) ?? const [])
        .map((e) => TranscriptionChunk.fromJson(e as Map<String, dynamic>))
        .toList(),
    summary: json['summary'] as String?,
  );

  String toJsonString() => jsonEncode(toJson());
  static SessionLog fromJsonString(String s) =>
      fromJson(jsonDecode(s) as Map<String, dynamic>);
}
