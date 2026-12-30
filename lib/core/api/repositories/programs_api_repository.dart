import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/api_client.dart';
import 'package:noa/core/api/api_provider.dart';
import 'package:noa/core/api/api_response.dart';
import 'package:noa/core/api/endpoints.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/models/records/program_nodes.dart';

final _log = Logger('ProgramsApiRepository');

/// REST API repository for all program CRUD operations.
///
/// Handles:
/// - Program delete (`DELETE /api/programs/{id}/`)
/// - Node list  (`GET /api/programs/{id}/nodes/`)
/// - Node create (`POST /api/programs/{id}/nodes/`)
/// - Node update (`POST /api/programs/{id}/nodes/{nodeId}/`)
/// - Node delete (`DELETE /api/programs/{id}/nodes/{nodeId}/`)
///
/// Uses [ApiClient] which auto-attaches Bearer auth via the interceptor.
class ProgramsApiRepository {
  final ApiClient _apiClient;

  ProgramsApiRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  /// Execute waits for the AI step: the server gives Gemini 120 s and its
  /// worker 180 s, so the global 30 s cut runs off slow replies.
  static const executeReceiveTimeout = Duration(seconds: 150);

  /// Up to 4 MiB of attachments over a weak uplink.
  static const executeSendTimeout = Duration(seconds: 60);

  // ─────────────────────────────────────────────────────────────────────────
  // Program DELETE
  // ─────────────────────────────────────────────────────────────────────────

  /// Delete a program by ID.
  ///
  /// Returns true on success (204 No Content).
  Future<bool> deleteProgram(String programId) async {
    _log.info('Deleting program: $programId');

    final response = await _apiClient.delete<dynamic>(
      ApiEndpoints.programDelete(programId),
    );

    switch (response) {
      case ApiSuccess():
        _log.info('Program deleted: $programId');
        return true;
      case ApiError(:final exception):
        _log.warning('Failed to delete program $programId: $exception');
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Nodes — List
  // ─────────────────────────────────────────────────────────────────────────

  /// List all nodes for a program.
  Future<List<ProgramNodes>> listNodes(String programId) async {
    _log.fine('Listing nodes for program: $programId');

    final response = await _apiClient.get<dynamic>(
      ApiEndpoints.programNodes(programId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        if (data is List) {
          final nodes = <ProgramNodes>[];
          for (final item in data) {
            if (item is Map<String, dynamic>) {
              try {
                nodes.add(ProgramNodes.fromMap(item));
              } catch (e) {
                _log.warning('Skipping malformed node: $e');
              }
            }
          }
          _log.fine('Fetched ${nodes.length} nodes for program $programId');
          return nodes;
        }
        _log.warning('Unexpected nodes response: ${data.runtimeType}');
        return [];
      case ApiError(:final exception):
        _log.warning('Failed to list nodes for $programId: $exception');
        throw exception;
    }
  }

  /// Fetch a single node (use when list sync missed one node).
  Future<ProgramNodes?> getNode({
    required String programId,
    required String nodeId,
  }) async {
    _log.fine('GET node $nodeId for program $programId');

    final response = await _apiClient.get<Map<String, dynamic>>(
      ApiEndpoints.programNodeRetrieve(programId, nodeId),
    );

    switch (response) {
      case ApiSuccess(:final data):
        try {
          return ProgramNodes.fromMap(data);
        } catch (e) {
          _log.warning('Malformed node $nodeId: $e');
          return null;
        }
      case ApiError(:final exception):
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Nodes — Create
  // ─────────────────────────────────────────────────────────────────────────

  /// Create a new node for a program.
  Future<ProgramNodes> createNode({
    required String programId,
    required String userId,
    required String nodeId,
    required String idName,
    required String type,
    String? label,
    Map<String, dynamic>? noaConfig,
    double? x,
    double? y,
    String? connections,
    String? ports,
    String? fields,
    String? nodeState,
    String? offset,
  }) async {
    _log.info('Creating node $nodeId for program $programId');
    await MiniAppNodeSecrets.keepOnPhone(programId, nodeId, noaConfig);

    final body = <String, dynamic>{
      'userId': userId,
      'programId': programId,
      'nodeId': nodeId,
      'idName': idName,
      'type': type,
      'label': ?label,
      // Private header values and the OpenClaw token never leave the phone.
      'noaConfig': ?MiniAppNodeSecrets.stripConfig(noaConfig),
      'x': ?x,
      'y': ?y,
      'connections': ?connections,
      'ports': ?ports,
      'fields': ?fields,
      'state': ?nodeState,
      'offset': ?offset,
    };

    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programNodeCreate(programId),
      data: body,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final node = ProgramNodes.fromMap(data);
        _log.info('Node created: $nodeId');
        return node;
      case ApiError(:final exception):
        _log.warning('Failed to create node $nodeId: $exception');
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Nodes — Update
  // ─────────────────────────────────────────────────────────────────────────

  /// Update an existing node.
  Future<ProgramNodes> updateNode({
    required String programId,
    required String nodeId,
    String? label,
    Map<String, dynamic>? noaConfig,
    double? x,
    double? y,
    String? connections,
    String? ports,
    String? fields,
    String? nodeState,
    String? offset,
  }) async {
    _log.info('Updating node $nodeId in program $programId');
    await MiniAppNodeSecrets.keepOnPhone(programId, nodeId, noaConfig);

    final body = <String, dynamic>{
      'label': ?label,
      // Private header values and the OpenClaw token never leave the phone.
      'noaConfig': ?MiniAppNodeSecrets.stripConfig(noaConfig),
      'x': ?x,
      'y': ?y,
      'connections': ?connections,
      'ports': ?ports,
      'fields': ?fields,
      'state': ?nodeState,
      'offset': ?offset,
    };

    final response = await _apiClient.patch<Map<String, dynamic>>(
      ApiEndpoints.programNodeUpdate(programId, nodeId),
      data: body,
    );

    switch (response) {
      case ApiSuccess(:final data):
        final node = ProgramNodes.fromMap(data);
        _log.info('Node updated: $nodeId');
        return node;
      case ApiError(:final exception):
        _log.warning('Failed to update node $nodeId: $exception');
        throw exception;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Nodes — Delete
  // ─────────────────────────────────────────────────────────────────────────

  /// POST `/api/programs/{id}/nodes/{node_id}/` — node **update** only
  /// (`program_node_update_via_post`). Does not run the node.
  Future<Map<String, dynamic>> postNode({
    required String programId,
    required String nodeId,
    required Map<String, dynamic> body,
  }) async {
    _log.fine('POST node $nodeId for program $programId');

    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programNodePost(programId, nodeId),
      data: body,
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// POST `/api/programs/{id}/nodes/{node_id}/execute/` — run a single node
  /// server-side and return its generated output (`program_node_execute`).
  ///
  /// Body: { node, context, attachments?, programId, userId }.
  /// Response: { ok, success, output, metadata?, error? }.
  Future<Map<String, dynamic>> executeNode({
    required String programId,
    required String nodeId,
    required Map<String, dynamic> body,
  }) async {
    _log.fine('EXECUTE node $nodeId for program $programId');

    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programNodeExecute(programId, nodeId),
      data: body,
      options: Options(
        sendTimeout: executeSendTimeout,
        receiveTimeout: executeReceiveTimeout,
      ),
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Live Translator cloud translation of one sentence. The server uses the
  /// stored node's targetLanguage; [sourceLanguage] is `auto` or a code.
  /// Returns `{translation, sourceLanguage, seq}`.
  Future<Map<String, dynamic>> translateText({
    required String programId,
    required String nodeId,
    required String text,
    required String sourceLanguage,
    required int seq,
  }) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programNodeTranslate(programId, nodeId),
      data: {'text': text, 'sourceLanguage': sourceLanguage, 'seq': seq},
      options: Options(
        sendTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      ),
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<Map<String, dynamic>> createConnection({
    required String programId,
    required String userId,
    required String sourceNodeId,
    required String targetNodeId,
    String? connectionType,
    String? version,
  }) async {
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programConnections(programId),
      data: {
        'userId': userId,
        'programId': programId,
        'sourceNodeId': sourceNodeId,
        'targetNodeId': targetNodeId,
        'connectionType': ?connectionType,
        'version': ?version,
      },
    );

    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }

  Future<void> deleteConnection({
    required String programId,
    required String connectionId,
  }) async {
    final response = await _apiClient.delete<dynamic>(
      ApiEndpoints.programConnectionDelete(programId, connectionId),
    );

    switch (response) {
      case ApiSuccess():
        return;
      case ApiError(:final exception):
        throw exception;
    }
  }

  /// Delete a node from a program.
  Future<bool> deleteNode({
    required String programId,
    required String nodeId,
  }) async {
    _log.info('Deleting node $nodeId from program $programId');

    final response = await _apiClient.delete<dynamic>(
      ApiEndpoints.programNodeDelete(programId, nodeId),
    );

    switch (response) {
      case ApiSuccess():
        _log.info('Node deleted: $nodeId');
        return true;
      case ApiError(:final exception):
        _log.warning('Failed to delete node $nodeId: $exception');
        throw exception;
    }
  }

  /// POST `/api/program-executions/` — report one end of a mini-app run.
  ///
  /// Body: { programId, executionId, trigger, status, startedAt?,
  /// completedAt?, error? }. The server upserts on `executionId`, so
  /// run-start and run-end are both plain POSTs and either may arrive alone.
  Future<Map<String, dynamic>> reportProgramExecution(
    Map<String, dynamic> body,
  ) async {
    _log.fine('POST program execution ${body['executionId']}');
    final response = await _apiClient.post<Map<String, dynamic>>(
      ApiEndpoints.programExecutions,
      data: body,
    );
    switch (response) {
      case ApiSuccess(:final data):
        return data;
      case ApiError(:final exception):
        throw exception;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Riverpod provider
// ─────────────────────────────────────────────────────────────────────────────

final programsApiRepositoryProvider = Provider<ProgramsApiRepository>((ref) {
  final apiClient = ref.read(apiClientProvider);
  return ProgramsApiRepository(apiClient: apiClient);
});
