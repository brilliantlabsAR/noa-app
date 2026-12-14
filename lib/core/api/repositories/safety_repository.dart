import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/base_repository.dart';
import 'package:noa/core/api/endpoints.dart';

final _log = Logger('SafetyRepository');

/// What a report is about (`target_type`).
enum ReportTargetType {
  user('user'),
  npc('npc'),
  program('program'),
  post('post'),
  postReply('post_reply'),

  /// A DM (only the two people in it may report it).
  dm('dm');

  const ReportTargetType(this.wire);

  /// The value noaapi's report `target_type` accepts.
  final String wire;
}

/// Why it is reported (`reason`).
enum ReportReason {
  offensive('offensive'),
  harassment('harassment'),
  hate('hate'),
  sexual('sexual'),
  violence('violence'),
  childSafety('child_safety'),
  spam('spam'),
  impersonation('impersonation'),
  privacy('privacy'),

  /// Content the reporter believes is against the law (EU DSA notices).
  illegal('illegal'),
  other('other');

  const ReportReason(this.wire);

  /// The value noaapi's report `reason` choices accept.
  final String wire;
}

/// What the reporter saw, frozen with the report so moderators see it even
/// if the creator edits it later.
class ReportSnapshot {
  const ReportSnapshot({this.name, this.text, this.imageUrl});

  final String? name;
  final String? text;
  final String? imageUrl;

  Map<String, dynamic> toJson() => {
    if (name != null && name!.trim().isNotEmpty) 'name': name!.trim(),
    if (text != null && text!.trim().isNotEmpty) 'text': text!.trim(),
    if (imageUrl != null && imageUrl!.trim().isNotEmpty)
      'image_url': imageUrl!.trim(),
  };
}

/// Report / block / support. Responses are read
/// loosely: missing or renamed fields never throw.
class SafetyRepository extends BaseRepository {
  SafetyRepository({required ApiClient apiClient}) : super(apiClient);

  /// `POST /api/reports/` — 201 new, 200 when the same report already exists.
  Future<void> report({
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String? note,
    ReportSnapshot? snapshot,
  }) async {
    final snap = snapshot?.toJson() ?? const <String, dynamic>{};
    final response = await apiClient.post<dynamic>(
      ApiEndpoints.reports,
      data: {
        'target_type': targetType.wire,
        'target_id': targetId,
        'reason': reason.wire,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        if (snap.isNotEmpty) 'snapshot': snap,
      },
    );
    switch (response) {
      case ApiSuccess():
        _log.info('[SAFETY] reported ${targetType.wire} $targetId');
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `POST /api/users/{id}/block/`.
  Future<void> block(String userId) async {
    final response = await apiClient.post<dynamic>(
      ApiEndpoints.userBlock(userId),
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `DELETE /api/users/{id}/block/`.
  Future<void> unblock(String userId) async {
    final response = await apiClient.delete<dynamic>(
      ApiEndpoints.userBlock(userId),
    );
    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `GET /api/users/me/blocks/` → blocked user ids.
  Future<Set<String>> fetchBlockedIds() async {
    final response = await apiClient.get<dynamic>(ApiEndpoints.myBlocks);
    switch (response) {
      case ApiSuccess(:final data):
        return parseBlockedIds(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `GET /api/safety/support/` → support email, null when absent.
  Future<String?> fetchSupportEmail() async {
    final response = await apiClient.get<dynamic>(ApiEndpoints.safetySupport);
    switch (response) {
      case ApiSuccess(:final data):
        return parseSupportEmail(data);
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// `{"user_ids": [...]}`; also accepts a bare list (ids or user objects)
  /// or another wrapper key (`blocked_user_ids`, `blocked_users`, `results`,
  /// `data`, `ids`).
  static Set<String> parseBlockedIds(Object? data) {
    Object? list = data;
    if (data is Map) {
      list =
          data['user_ids'] ??
          data['blocked_user_ids'] ??
          data['blocked_users'] ??
          data['results'] ??
          data['data'] ??
          data['ids'];
    }
    if (list is! List) {
      return const {};
    }
    final ids = <String>{};
    for (final item in list) {
      final id = _idOf(item);
      if (id != null) {
        ids.add(id);
      }
    }
    return ids;
  }

  /// A user id from an id string or a user object (`id`, `user_id`,
  /// `blocked_user_id`, or a nested `user`).
  static String? _idOf(Object? item) {
    if (item is String || item is num) {
      final s = item.toString().trim();
      return s.isEmpty ? null : s;
    }
    if (item is Map) {
      for (final key in const ['blocked_user_id', 'userId', 'user_id', 'id']) {
        final v = item[key];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
      final nested = item['user'];
      if (nested != null) {
        return _idOf(nested);
      }
    }
    return null;
  }

  static String? parseSupportEmail(Object? data) {
    if (data is! Map) {
      return null;
    }
    final candidates = [
      data['email'],
      data['support_email'],
      data['contact_email'],
      if (data['contact'] is Map) (data['contact'] as Map)['email'],
      if (data['support'] is Map) (data['support'] as Map)['email'],
    ];
    for (final c in candidates) {
      final s = c?.toString().trim() ?? '';
      if (s.contains('@')) {
        return s;
      }
    }
    return null;
  }
}

final safetyRepositoryProvider = Provider<SafetyRepository>((ref) {
  return SafetyRepository(apiClient: ref.read(apiClientProvider));
});
