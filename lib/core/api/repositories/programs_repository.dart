import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/features/programs/utils/mini_app_log.dart';
import 'package:noa/features/programs/utils/miniapp_job_payload.dart';

final _log = Logger('ProgramsRepository');

/// REST API repository for programs and program requests.
///
/// Handles fetching programs (GET) and creating program requests (POST).
/// Uses [ApiClient] which auto-attaches Bearer auth via the interceptor.
class ProgramsRepository {
  final ApiClient _apiClient;

  ProgramsRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  // ─────────────────────────────────────────────────────────────────────────
  // Programs (GET)
  // ─────────────────────────────────────────────────────────────────────────

  /// Library catalog: programs owned by the authenticated user.
  ///
  /// `GET /api/programs/` with no query params.
  Future<List<Map<String, dynamic>>> listPrograms() async {
    _log.fine('Fetching programs list');
    // Page by page so no single response carries every graph; the app still
    // needs the whole list (voice runs by name, installed badges).
    final all = <Map<String, dynamic>>[];
    for (var page = 1; page <= _ownListMaxPages; page++) {
      final result = await _getProgramsPage(
        page: page,
        pageSize: ownListPageSize,
      );
      all.addAll(result.items);
      if (!result.hasMore) {
        break;
      }
    }
    _log.fine('Programs list response: ${all.length} program(s)');
    return all;
  }

  /// Every app the user owns as `{id, name, description, updatedAt}`, from
  /// `GET /api/programs/index/`: small and unpaged, for voice and name checks.
  /// Null when the server predates the index (404): callers then use
  /// [listPrograms].
  Future<List<Map<String, dynamic>>?> listProgramIndex() async {
    final response = await _apiClient.get<dynamic>(
      '${ApiEndpoints.programs}index/',
    );
    switch (response) {
      case ApiSuccess(:final data):
        if (data is! List) {
          return null;
        }
        return [
          for (final e in data)
            if (e is Map<String, dynamic>) e,
        ];
      case ApiError(:final exception):
        if (exception.statusCode == 404) {
          _log.info('Programs index not on this server — using the full list');
          return null;
        }
        throw exception;
    }
  }

  /// One page of the user's own apps, newest first, with full rows.
  /// [search] runs on the server (name, description, tag).
  Future<ProgramListPage> listProgramsPage({
    required int page,
    String search = '',
  }) {
    return _getProgramsPage(
      page: page,
      pageSize: ownListPageSize,
      extra: {if (search.trim().isNotEmpty) 'search': search.trim()},
    );
  }

  /// Own-apps page size. 50 keeps each response small; most people fit in one.
  static const int ownListPageSize = 50;

  /// Store page size: about two screens of cards.
  static const int storePageSize = 20;

  /// Stop after this many own-app pages (10,000 apps) whatever `next` says.
  static const int _ownListMaxPages = 200;

  /// One page of `GET /api/programs/` (`page` / `page_size`). A server that
  /// predates paging answers with the whole list as a bare array: that is
  /// returned as one page with no more after it.
  Future<ProgramListPage> _getProgramsPage({
    required int page,
    required int pageSize,
    Map<String, dynamic> extra = const {},
  }) async {
    final response = await _apiClient.get<dynamic>(
      ApiEndpoints.programs,
      queryParameters: {...extra, 'page': '$page', 'page_size': '$pageSize'},
    );
    switch (response) {
      case ApiSuccess(:final data):
        return ProgramListPage.fromResponse(data);
      case ApiError(:final exception):
        _log.warning('Failed to fetch programs page $page: $exception');
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Miniapp jobs — POST/GET /api/programs/requests/
  // ─────────────────────────────────────────────────────────────────────────

  /// Enqueues server-side miniapp generation (VibeCode / LiveKit).
  ///
  /// Status updates arrive via FCM (`type: miniapp_job`, `category: miniapp`).
  /// [programId] (an app the user owns) turns the request into an edit of
  /// that app — noaapi cuts a new version instead of creating a program.
  Future<MiniappJobResult> createMiniappRequest({
    required String programName,
    required String description,
    String? notes,
    String? programId,
  }) async {
    _log.info(
      'Creating miniapp request: programName=$programName '
      'description=${description.length} chars'
      '${programId != null && programId.isNotEmpty ? ' edit=$programId' : ''}',
    );

    final body = <String, dynamic>{
      'programName': programName,
      'description': description,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
      if (programId != null && programId.isNotEmpty) 'programId': programId,
    };

    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programRequestsList,
      data: body,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final result = MiniappJobResult.fromMap(data);
        _log.info('Miniapp request created: id=${result.id}');
        return result;
      case ApiError(:final exception):
        _log.warning('Failed to create miniapp request: $exception');
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Program detail / publish / likes
  // ─────────────────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> createProgram(Map<String, dynamic> data) async {
    _log.info('Creating program');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programs,
      data: data,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<Map<String, dynamic>> getProgram(String programId) async {
    _log.info('Fetching program: $programId');
    final response = await _apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.programDetail(programId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<Map<String, dynamic>> patchProgram(
    String programId,
    Map<String, dynamic> updates,
  ) async {
    if (updates.isEmpty) {
      return getProgram(programId);
    }

    _log.info('Patching program $programId: ${updates.keys.join(', ')}');
    final response = await _apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.programDetail(programId),
      data: updates,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Submit a mini-app for store review (moderation queue).
  Future<Map<String, dynamic>> submitPublish({
    required String programId,
    String? remark,
  }) async {
    _log.info('Submit publish for review program=$programId');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programSubmitPublish(programId),
      data: {if (remark != null && remark.isNotEmpty) 'remark': remark},
    );

    switch (response) {
      case ApiSuccess(:final data):
        if (data['ok'] == false) {
          throw Exception(
            data['error']?.toString() ?? 'Submit for review failed',
          );
        }
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Moderator approve/reject (admin tooling — not used in author publish flow).
  Future<Map<String, dynamic>> reviewPublish({
    required String programId,
    required String status,
    String? remark,
  }) async {
    _log.info('Review publish program=$programId status=$status');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programReviewPublish(programId),
      data: {
        'status': status,
        if (remark != null && remark.isNotEmpty) 'remark': remark,
      },
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Install a published program from the store (copies ProgramNode graph server-side).
  Future<Map<String, dynamic>> downloadProgram(
    String programId, {
    bool autoUpdate = false,
  }) async {
    _log.info('Downloading program from store: $programId');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programDownload(programId),
      data: {'autoUpdate': autoUpdate},
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Server-side duplicate (graph + metadata copied on backend).
  Future<String> duplicateProgram(String programId) async {
    _log.info('Duplicating program: $programId');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programDuplicate(programId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        final newId = data['id']?.toString();
        if (newId == null || newId.isEmpty) {
          throw Exception('Duplicate response missing program id');
        }
        return newId;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Publish a new store version (does not replace listing identity — bumps version).
  Future<Map<String, dynamic>> publishVersion({
    required String programId,
    required String version,
    List<Map<String, dynamic>>? nodes,
    bool notifyDownloaders = true,
  }) async {
    _log.info('Publishing version=$version program=$programId');
    final body = <String, dynamic>{
      'version': version,
      'notifyDownloaders': notifyDownloaders,
    };
    if (nodes != null && nodes.isNotEmpty) {
      body['nodes'] = nodes;
    }

    final response = await _apiClient.put<Map<String, dynamic>>(
      ApiEndpoints.programVersion(programId),
      data: body,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Unpublish from store (PATCH published flag off + graph permissions).
  Future<Map<String, dynamic>> unpublishProgram(String programId) async {
    return patchProgram(programId, {'published': false});
  }

  Future<bool> deleteProgram(String programId) async {
    _log.info('Deleting program: $programId');
    final response = await _apiClient.delete<dynamic>(
      ApiEndpoints.programDelete(programId),
    );

    switch (response) {
      case ApiSuccess():
        return true;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Toggle like on the Store listing (server ignores body; returns final state).
  ///
  /// Backend `POST /api/programs/{id}/like/` is a pure toggle — do not send
  /// signed deltas. Always trust [isLiked] / [likeCount] from the response.
  Future<({bool isLiked, int likeCount})> toggleProgramLike({
    required String programId,
  }) async {
    _log.info('Toggle like program=$programId');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programLike(programId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        return (
          isLiked: data['isLiked'] == true,
          likeCount: (data['likeCount'] as num?)?.toInt() ?? 0,
        );
      case ApiError(:final exception):
        throw exception;
    }
  }

  @Deprecated('Use toggleProgramLike — server ignores delta')
  Future<({bool isLiked, int likeCount})> adjustLikeCount({
    required String programId,
    required int delta,
  }) {
    return toggleProgramLike(programId: programId);
  }

  /// Store catalog: community programs published to the store.
  ///
  /// `GET /api/programs/?published=true`
  ///
  /// **Backend contract:** only rows with `published == true` (and approved
  /// moderation if applicable). May include programs from any author. Must NOT
  /// be the same unfiltered list as [listPrograms].
  ///
  /// One page at a time, newest approval first. [search] runs on the server
  /// (name, description, tag), so it finds apps on pages not loaded yet.
  Future<ProgramListPage> listPublishedProgramsPage({
    required int page,
    int pageSize = storePageSize,
    String search = '',
  }) async {
    _log.info('Fetching published programs page $page');
    final result = await _getProgramsPage(
      page: page,
      pageSize: pageSize,
      extra: {
        'published': 'true',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    _log.info(
      'Published programs page $page: ${result.items.length} '
      'of ${result.count ?? '?'}',
    );
    return result;
  }

  /// In-flight miniapp jobs (`queued` / `pending`).
  Future<List<Map<String, dynamic>>> listMiniappRequests() async {
    MiniAppLog.get('requests', source: 'api');
    final response = await _apiClient.get<dynamic>(
      ApiEndpoints.programRequestsList,
    );

    switch (response) {
      case ApiSuccess(:final data):
        if (data is List) {
          final list = data
              .map((e) => e is Map<String, dynamic> ? e : <String, dynamic>{})
              .toList();
          MiniAppLog.get('requests', nodes: list.length, source: 'api');
          return list;
        }
        return [];
      case ApiError(:final exception):
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Discovery helpers
  // ─────────────────────────────────────────────────────────────────────────

  /// Fetch programs and return as a JSON-encoded list of {name, description}
  /// for the discover_mini_apps RPC tool.
  Future<String> discoverMiniAppsJson() async {
    try {
      final programs = await listProgramIndex() ?? await listPrograms();
      final simplified = programs.map((p) {
        return {
          'name': (p['name'] ?? '').toString(),
          'description': (p['description'] ?? '').toString(),
        };
      }).toList();
      return jsonEncode(simplified);
    } catch (e) {
      _log.warning('discoverMiniApps failed: $e');
      return jsonEncode([]);
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Models
// ─────────────────────────────────────────────────────────────────────────────

/// Result of `POST /api/programs/requests/` (job_requests row).
class MiniappJobResult {
  final int id;
  final String status;
  final Map<String, dynamic> payload;
  final String? error;

  /// Row `program_id`: reserved when the job is created, so a
  /// "Building…" card links to the app before the build finishes. Empty on
  /// older servers; the payload's `programId` (edits) is the fallback.
  final String rowProgramId;

  /// Row `created_at`; null on older servers.
  final DateTime? createdAt;

  const MiniappJobResult({
    required this.id,
    required this.status,
    required this.payload,
    this.error,
    this.rowProgramId = '',
    this.createdAt,
  });

  String get descriptionText => MiniappJobPayload.description(payload);

  String get programId => rowProgramId.isNotEmpty
      ? rowProgramId
      : MiniappJobPayload.programId(payload);

  factory MiniappJobResult.fromMap(Map<String, dynamic> map) {
    final rawPayload = map['payload'];
    final Map<String, dynamic> payloadMap;
    if (rawPayload is Map) {
      payloadMap = rawPayload.cast<String, dynamic>();
    } else {
      payloadMap = <String, dynamic>{};
    }
    return MiniappJobResult(
      id: (map['id'] as num?)?.toInt() ?? 0,
      status: (map['status'] ?? 'queued').toString(),
      payload: payloadMap,
      error: map['error']?.toString(),
      rowProgramId: (map['program_id'] ?? '').toString().trim(),
      createdAt: DateTime.tryParse((map['created_at'] ?? '').toString()),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final programsRepositoryProvider = Provider<ProgramsRepository>((ref) {
  final apiClient = ref.read(apiClientProvider);
  return ProgramsRepository(apiClient: apiClient);
});

/// One page of a program list response.
class ProgramListPage {
  const ProgramListPage({
    required this.items,
    required this.hasMore,
    this.count,
  });

  final List<Map<String, dynamic>> items;
  final bool hasMore;

  /// Total across all pages, when the server says.
  final int? count;

  /// Reads `{count, next, results}`, or a bare array from a server without
  /// paging (the whole list, nothing after it).
  factory ProgramListPage.fromResponse(Object? data) {
    List<Map<String, dynamic>> rows(Object? raw) => raw is List
        ? [
            for (final e in raw)
              if (e is Map<String, dynamic>) e,
          ]
        : const [];
    if (data is List) {
      return ProgramListPage(items: rows(data), hasMore: false);
    }
    if (data is Map<String, dynamic>) {
      return ProgramListPage(
        items: rows(data['results']),
        hasMore: data['next'] != null,
        count: (data['count'] as num?)?.toInt(),
      );
    }
    return const ProgramListPage(items: [], hasMore: false);
  }
}
