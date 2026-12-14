import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/utils/program_config_migrate.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/services/program_record_ensurer.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';
import 'package:noa/models/records/program_nodes.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'program_nodes_provider.freezed.dart';
part 'program_nodes_provider.g.dart';

final _log = Logger('ProgramNodesProvider');

@freezed
sealed class ProgramNodesState with _$ProgramNodesState {
  const factory ProgramNodesState({
    @Default(<String, ProgramNodes>{}) Map<String, ProgramNodes> nodesByNodeId,
    @Default(false) bool isLoading,
    String? lastError,
  }) = _ProgramNodesState;

  const ProgramNodesState._();

  List<ProgramNodes> get nodes => nodesByNodeId.values.toList();

  List<ProgramNodes> nodesForProgram(String programId) {
    return nodes.where((node) => node.programId == programId).toList();
  }
}

@Riverpod(keepAlive: true)
class ProgramNodesNotifier extends _$ProgramNodesNotifier {
  @override
  ProgramNodesState build() {
    return const ProgramNodesState();
  }

  ProgramsApiRepository get _api => ref.read(programsApiRepositoryProvider);

  String? get _userId => ref.read(appStateManagerProvider).userId;

  /// Editor stores node config as JSON text; Django expects a JSON object.
  Map<String, dynamic>? _noaConfigForApi(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return ProgramConfigMigrate.migrateConfig(decoded);
      }
      if (decoded is Map) {
        return ProgramConfigMigrate.migrateConfig(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (e) {
      _log.warning('noaConfig is not valid JSON — omitting from API body: $e');
    }
    return null;
  }

  Future<ProgramNodes> createNode({
    required String programId,
    required String nodeId,
    required String idName,
    required String type,
    String? label,
    String? noaConfig,
    double? x,
    double? y,
    String? connections,
    String? ports,
    String? fields,
    String? nodeState,
    String? offset,
  }) async {
    if (nodeId.isEmpty) {
      throw Exception('Node ID cannot be empty');
    }

    final previousState = state;
    final uid = _userId ?? '';

    try {
      final resolvedProgramId = await ensureProgramIdOnServer(
        programId: programId,
        userId: _userId,
        cloud: ref.read(programsCloudServiceProvider),
        programsNotifier: ref.read(programsNotifierProvider.notifier),
        programsById: ref.read(programsNotifierProvider).programsById,
      );

      final configMap = _noaConfigForApi(noaConfig);
      final canonicalType = ProgramConstants.normalizeType(
        type,
        configMap ?? {},
      );

      final optimisticNode = ProgramNodes(
        programId: resolvedProgramId,
        nodeId: nodeId,
        idName: idName,
        type: canonicalType,
        label: label,
        noaConfig: noaConfig,
        x: x,
        y: y,
        connections: connections,
        ports: ports,
        fields: fields,
        state: nodeState,
        offset: offset,
        userId: uid,
      );

      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      nextMap[nodeId] = optimisticNode;

      state = state.copyWith(
        nodesByNodeId: nextMap,
        isLoading: true,
        lastError: null,
      );

      final node = await _api.createNode(
        programId: resolvedProgramId,
        userId: uid,
        nodeId: nodeId,
        idName: idName,
        type: canonicalType,
        label: label,
        noaConfig: configMap,
        x: x,
        y: y,
        connections: connections,
        ports: ports,
        fields: fields,
        nodeState: nodeState,
        offset: offset,
      );

      final confirmedMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      confirmedMap[nodeId] = node;

      state = state.copyWith(
        nodesByNodeId: confirmedMap,
        isLoading: false,
        lastError: null,
      );

      _log.info('Created node: $nodeId for program: $programId');
      return node;
    } catch (e) {
      state = previousState.copyWith(isLoading: false, lastError: e.toString());
      _log.severe('Failed to create node: $nodeId - $e');
      rethrow;
    }
  }

  Future<ProgramNodes> updateNode({
    required String nodeId,
    String? programId,
    String? label,
    String? noaConfig,
    double? x,
    double? y,
    String? connections,
    String? ports,
    String? fields,
    String? nodeState,
    String? offset,
  }) async {
    final previousState = state;
    final existingNode = state.nodesByNodeId[nodeId];

    if (existingNode == null) {
      throw Exception('Cannot update non-existent node: $nodeId');
    }

    try {
      final optimisticNode = ProgramNodes(
        userId: existingNode.userId,
        programId: existingNode.programId,
        nodeId: existingNode.nodeId,
        idName: existingNode.idName,
        type: existingNode.type,
        label: label ?? existingNode.label,
        noaConfig: noaConfig ?? existingNode.noaConfig,
        x: x ?? existingNode.x,
        y: y ?? existingNode.y,
        connections: connections ?? existingNode.connections,
        ports: ports ?? existingNode.ports,
        fields: fields ?? existingNode.fields,
        state: nodeState ?? existingNode.state,
        offset: offset ?? existingNode.offset,
      );

      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      nextMap[nodeId] = optimisticNode;

      state = state.copyWith(
        nodesByNodeId: nextMap,
        isLoading: true,
        lastError: null,
      );

      final updatedNode = await _api.updateNode(
        programId: programId ?? existingNode.programId,
        nodeId: nodeId,
        label: label,
        noaConfig: _noaConfigForApi(noaConfig ?? existingNode.noaConfig),
        x: x,
        y: y,
        connections: connections,
        ports: ports,
        fields: fields,
        nodeState: nodeState,
        offset: offset,
      );

      final confirmedMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      confirmedMap[nodeId] = updatedNode;

      state = state.copyWith(
        nodesByNodeId: confirmedMap,
        isLoading: false,
        lastError: null,
      );

      _log.info('Updated node: $nodeId');
      return updatedNode;
    } catch (e) {
      state = previousState.copyWith(isLoading: false, lastError: e.toString());
      _log.severe('Failed to update node: $nodeId - $e');
      rethrow;
    }
  }

  Future<void> deleteNode(String nodeId, {String? programId}) async {
    final previousState = state;
    try {
      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      final existingNode = nextMap[nodeId];
      nextMap.remove(nodeId);

      state = state.copyWith(
        nodesByNodeId: nextMap,
        isLoading: true,
        lastError: null,
      );

      final pid = programId ?? existingNode?.programId ?? '';
      await _api.deleteNode(programId: pid, nodeId: nodeId);

      state = state.copyWith(isLoading: false, lastError: null);

      _log.info('Deleted node: $nodeId');
    } catch (e) {
      state = previousState.copyWith(isLoading: false, lastError: e.toString());
      _log.severe('Failed to delete node: $nodeId - $e');
      rethrow;
    }
  }

  /// Loads one node when missing from cache (e.g. partial list sync).
  Future<ProgramNodes?> ensureNodeLoaded({
    required String programId,
    required String nodeId,
  }) async {
    final cached = state.nodesByNodeId[nodeId];
    if (cached != null) {
      return cached;
    }

    try {
      final node = await _api.getNode(programId: programId, nodeId: nodeId);
      if (node == null) {
        return null;
      }
      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      nextMap[nodeId] = node;
      state = state.copyWith(nodesByNodeId: nextMap);
      return node;
    } catch (e) {
      _log.warning('ensureNodeLoaded failed for $nodeId: $e');
      return null;
    }
  }

  Future<void> syncFromRemote(String programId) async {
    try {
      state = state.copyWith(isLoading: true, lastError: null);

      final nodes = await _api.listNodes(programId);

      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      nextMap.removeWhere((key, node) => node.programId == programId);

      for (final node in nodes) {
        nextMap[node.nodeId] = node;
      }

      state = state.copyWith(
        nodesByNodeId: nextMap,
        isLoading: false,
        lastError: null,
      );

      _log.info('Synced ${nodes.length} nodes for program: $programId');
    } catch (e) {
      state = state.copyWith(isLoading: false, lastError: e.toString());
      _log.severe('Failed to sync nodes for program: $programId - $e');
      rethrow;
    }
  }

  void upsertNodeFromRemote(Map<String, dynamic> doc) {
    try {
      final node = ProgramNodes.fromMap(doc);
      final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
      nextMap[node.nodeId] = node;

      state = state.copyWith(nodesByNodeId: nextMap);
      _log.info('Upserted node from remote: ${node.nodeId}');
    } catch (e) {
      _log.warning('Failed to upsert node from remote: $e');
    }
  }

  void removeNodeFromRemote(String nodeId) {
    final nextMap = Map<String, ProgramNodes>.from(state.nodesByNodeId);
    nextMap.remove(nodeId);

    state = state.copyWith(nodesByNodeId: nextMap);
    _log.info('Removed node from remote: $nodeId');
  }
}

final nodesByProgramProvider = Provider.family<List<ProgramNodes>, String>((
  ref,
  programId,
) {
  return ref.watch(programNodesNotifierProvider).nodesForProgram(programId);
});

final nodeByIdProvider = Provider.family<ProgramNodes?, String>((ref, nodeId) {
  return ref.watch(programNodesNotifierProvider).nodesByNodeId[nodeId];
});
