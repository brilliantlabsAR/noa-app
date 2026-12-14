import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/features/programs/utils/program_nodes_publish_payload.dart';
import 'package:noa/features/programs/utils/program_publish_review.dart';

final _log = Logger('ProgramsPublishService');

/// REST publish, duplicate, and version operations for programs.
class ProgramsPublishService {
  ProgramsPublishService(this._repository, this._nodesApi);

  final ProgramsRepository _repository;
  final ProgramsApiRepository _nodesApi;

  /// Submit mini-app for moderation ([ApiEndpoints.programSubmitPublish]).
  Future<Map<String, dynamic>> submitForStoreReview({
    required String programId,
    String? remark,
    Map<String, dynamic>? metadata,
  }) async {
    if (metadata != null && metadata.isNotEmpty) {
      await _repository.patchProgram(programId, metadata);
    }
    final data = await _repository.submitPublish(
      programId: programId,
      remark: remark,
    );
    _log.info('Submitted program=$programId for store review');
    return data;
  }

  /// Push a new semver to the store listing ([ApiEndpoints.programVersion]).
  Future<Map<String, dynamic>> publishVersionUpdate({
    required String programId,
    required String version,
    Map<String, dynamic>? flnodesProject,
    String? changelog,
    Map<String, dynamic>? metadata,
    bool notifyDownloaders = true,
  }) async {
    if (metadata != null && metadata.isNotEmpty) {
      await _repository.patchProgram(programId, metadata);
    }

    var nodes = nodesFromFlnodesProject(flnodesProject);
    if (nodes == null || nodes.isEmpty) {
      try {
        final remote = await _nodesApi.listNodes(programId);
        if (remote.isNotEmpty) {
          nodes = programNodesToPublishPayload(remote);
          _log.fine(
            'Version publish: sending ${nodes.length} nodes from nodes API',
          );
        }
      } catch (e, st) {
        _log.warning(
          'Version publish: could not load nodes from API (server may clone graph): $e',
          e,
          st,
        );
      }
    }

    final data = await _repository.publishVersion(
      programId: programId,
      version: version,
      nodes: nodes,
      notifyDownloaders: notifyDownloaders,
    );
    _log.info('Published version=$version for program=$programId');
    return data;
  }

  Future<String> duplicateProgram({required String programId}) async {
    final newId = await _repository.duplicateProgram(programId);
    _log.info('Duplicated program $programId → $newId');
    return newId;
  }

  Future<void> unpublishProgram({required String programId}) async {
    await _repository.unpublishProgram(programId);
    _log.info('Unpublished program=$programId');
  }

  Future<void> deleteProgram({required String programId}) async {
    await _repository.deleteProgram(programId);
    _log.info('Deleted program=$programId');
  }

  /// Toggle like — server decides final isLiked/likeCount.
  Future<({bool isLiked, int likeCount})> toggleLikeCount({
    required String programId,
  }) {
    return _repository.toggleProgramLike(programId: programId);
  }

  @Deprecated('Use toggleLikeCount')
  Future<({bool isLiked, int likeCount})> incrementLikeCount({
    required String programId,
  }) {
    return toggleLikeCount(programId: programId);
  }

  @Deprecated('Use toggleLikeCount')
  Future<({bool isLiked, int likeCount})> decrementLikeCount({
    required String programId,
  }) {
    return toggleLikeCount(programId: programId);
  }

  /// Maps API program JSON to review phase for publish UI.
  ProgramStoreReviewPhase reviewPhaseFromApi(Map<String, dynamic> data) {
    return parseProgramStoreReviewPhase(
      published: data['published'] == true,
      publishStatus: data['publishStatus']?.toString(),
    );
  }

  /// Encodes [flnodesProject] for version publish when nodes are not top-level.
  static String? encodeFlnodesForPatch(Map<String, dynamic>? project) {
    if (project == null || project.isEmpty) {
      return null;
    }
    return jsonEncode(project);
  }
}

final programsPublishServiceProvider = Provider<ProgramsPublishService>((ref) {
  return ProgramsPublishService(
    ref.read(programsRepositoryProvider),
    ref.read(programsApiRepositoryProvider),
  );
});
