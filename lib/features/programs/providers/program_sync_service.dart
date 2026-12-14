import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';

final programSyncServiceProvider = Provider<ProgramSyncService>((ref) {
  return ProgramSyncService(ref.watch(programsApiRepositoryProvider));
});

/// Graph mutations via Django programs REST (nodes + connections).
class ProgramSyncService {
  final ProgramsApiRepository _api;

  ProgramSyncService(this._api);

  Future<String> addNode({
    required String userId,
    required String programId,
    required String type,
    String? label,
    Map<String, dynamic>? config,
    required double x,
    required double y,
    required String nodeId,
  }) async {
    await _api.createNode(
      programId: programId,
      userId: userId,
      nodeId: nodeId,
      idName: nodeId,
      type: type,
      label: label,
      noaConfig: config,
      x: x,
      y: y,
    );
    return nodeId;
  }

  Future<void> updateNode({
    required String userId,
    required String programId,
    required String nodeId,
    Map<String, dynamic>? config,
    String? label,
    double? x,
    double? y,
  }) async {
    await _api.updateNode(
      programId: programId,
      nodeId: nodeId,
      label: label,
      noaConfig: config,
      x: x,
      y: y,
    );
  }

  Future<void> removeNode({
    required String userId,
    required String programId,
    required String nodeId,
  }) async {
    await _api.deleteNode(programId: programId, nodeId: nodeId);
  }

  Future<void> connectNodes({
    required String userId,
    required String programId,
    required String fromNodeId,
    required String toNodeId,
    String? connectionId,
  }) async {
    await _api.createConnection(
      programId: programId,
      userId: userId,
      sourceNodeId: fromNodeId,
      targetNodeId: toNodeId,
    );
  }
}
