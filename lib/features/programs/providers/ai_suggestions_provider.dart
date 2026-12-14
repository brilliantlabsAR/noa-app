import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:logging/logging.dart';

import 'package:noa/core/constants/program_constants.dart';

import 'package:noa/features/profile/providers/profile_provider.dart';

import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'ai_suggestions_provider.g.dart';

final _log = Logger('AiSuggestions');

class AiSuggestion {
  final String id;

  final String programId;

  final String userId;

  final String op;

  final String? nodeId; // nullable

  final Map<String, dynamic>? payload;

  final String status; // proposed|accepted|applied|rejected|error|pending

  final String? error;

  final int? seq;

  final String? correlationId;

  final String? appliedBy;

  final DateTime? appliedAt;

  AiSuggestion({
    required this.id,

    required this.programId,

    required this.userId,

    required this.op,

    required this.status,

    this.nodeId,

    this.payload,

    this.error,

    this.seq,

    this.correlationId,

    this.appliedBy,

    this.appliedAt,
  });

  factory AiSuggestion.fromRealtime(Map<String, dynamic> doc) {
    Map<String, dynamic>? parsedPayload;

    final raw = doc['payload'];

    if (raw is String && raw.isNotEmpty) {
      try {
        parsedPayload = jsonDecode(raw) as Map<String, dynamic>;
      } catch (_) {}
    } else if (raw is Map) {
      try {
        parsedPayload = Map<String, dynamic>.from(raw);
      } catch (_) {}
    }

    DateTime? appliedAt;

    final at = doc['appliedAt']?.toString();

    if (at != null && at.isNotEmpty) {
      try {
        appliedAt = DateTime.parse(at);
      } catch (_) {}
    }

    return AiSuggestion(
      id: (doc['\$id'] ?? doc['id'] ?? '').toString(),

      programId: (doc['programId'] ?? '').toString(),

      userId: (doc['userId'] ?? '').toString(),

      op: (doc['op'] ?? '').toString(),

      status: (doc['status'] ?? 'proposed').toString(),

      nodeId: (doc['nodeId']?.toString().isEmpty ?? true)
          ? null
          : doc['nodeId'].toString(),

      payload: parsedPayload,

      error: (doc['error'] as String?)?.toString(),

      seq: (doc['seq'] is num) ? (doc['seq'] as num).toInt() : null,

      correlationId: (doc['correlationId'] as String?)?.toString(),

      appliedBy: (doc['appliedBy'] as String?)?.toString(),

      appliedAt: appliedAt,
    );
  }
}

@Riverpod(keepAlive: true)
class AiSuggestions extends _$AiSuggestions {
  static final Set<String> _initializedPrograms = {};

  @override
  List<AiSuggestion> build(String programId) {
    _log.fine('AiSuggestions.build() called for programId: $programId');

    if (!_initializedPrograms.contains(programId)) {
      _log.fine('Scheduling initialization for programId: $programId');

      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadInitialSuggestions(programId);
      });
    } else {
      _log.fine('Program $programId already initialized');
    }

    return const [];
  }

  Future<void> _loadInitialSuggestions(String programId) async {
    if (_initializedPrograms.contains(programId)) {
      return;
    }

    try {
      _initializedPrograms.add(programId);

      _log.fine('Loading initial AI suggestions for program: $programId');

      final service = ref.read(aiSuggestionsServiceProvider);

      final userId = ref.read(userIdProvider);

      if (userId == null) {
        _log.warning('Cannot load suggestions: user not authenticated');

        return;
      }

      final rows = await service.listSuggestions(
        programId: programId,

        userId: userId,
      );

      final suggestions = rows
          .map(AiSuggestion.fromRealtime)
          .where(
            (s) => ProgramConstants.activeSuggestionStatuses.contains(s.status),
          )
          .toList();

      _log.fine(
        'Loaded ${suggestions.length} active suggestions for program $programId',
      );

      for (final suggestion in suggestions) {
        _log.fine(
          'Adding suggestion: ${suggestion.id} (${suggestion.op}) status=${suggestion.status}',
        );

        upsert(suggestion);
      }

      _log.fine(
        'AI suggestions provider initialized successfully for program: $programId',
      );
    } catch (e) {
      _log.warning(
        'Failed to load initial AI suggestions for program $programId: $e',
      );
    }
  }

  void upsert(AiSuggestion s) {
    final idx = state.indexWhere((x) => x.id == s.id);

    if (idx >= 0) {
      final copy = [...state];

      copy[idx] = s;

      state = copy;
    } else {
      state = [...state, s];
    }
  }

  void remove(String id) {
    state = state.where((s) => s.id != id).toList();
  }

  void clear() => state = const [];
}

/// Stub until AI suggestions REST endpoints exist.

class AiSuggestionsService {
  const AiSuggestionsService();

  Future<List<Map<String, dynamic>>> listSuggestions({
    required String programId,

    String? userId,

    int limit = 100,
  }) async {
    return [];
  }

  Future<void> updateStatus({
    required String suggestionId,

    required String userId,

    required String status,

    String? error,

    String? appliedBy,

    DateTime? appliedAt,
  }) async {}

  Future<void> delete({required String suggestionId}) async {}
}

final aiSuggestionsServiceProvider = Provider<AiSuggestionsService>((ref) {
  return const AiSuggestionsService();
});
