import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/repositories/programs_repository.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';

final programsCloudServiceProvider = Provider<ProgramsCloudService>((ref) {
  return ProgramsCloudService(ref.watch(programsRepositoryProvider));
});

/// Program document CRUD via Django REST (replaces API TablesDB).
class ProgramsCloudService {
  ProgramsCloudService(this._repository);

  final ProgramsRepository _repository;
  static final _log = Logger('ProgramsCloudService');

  Future<Map<String, dynamic>> getProgram(String programId) async {
    return _repository.getProgram(programId);
  }

  Future<Map<String, dynamic>> createProgram(Map<String, dynamic> data) async {
    return _repository.createProgram(data);
  }

  Future<Map<String, dynamic>> patchProgram(
    String programId,
    Map<String, dynamic> updates,
  ) async {
    return _repository.patchProgram(programId, updates);
  }

  Future<void> saveFlnodesProject(
    String programId,
    Map<String, dynamic> projectData,
  ) async {
    await patchProgram(programId, {
      'flnodesProject': jsonEncode(
        MiniAppNodeSecrets.stripProject(projectData),
      ),
    });
    _log.fine('Saved flnodesProject for $programId');
  }

  Map<String, dynamic>? decodeFlnodesProject(Map<String, dynamic> row) {
    final raw = row['flnodesProject'];
    if (raw == null) {
      return null;
    }
    if (raw is Map<String, dynamic>) {
      return raw;
    }
    final text = raw.toString();
    if (text.isEmpty) {
      return null;
    }
    try {
      return jsonDecode(text) as Map<String, dynamic>;
    } catch (e) {
      _log.warning('Invalid flnodesProject JSON for program: $e');
      return null;
    }
  }
}
