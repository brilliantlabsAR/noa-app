import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/features/programs/models/program_models.dart';
import 'package:noa/features/programs/providers/program_provider.dart';
import 'package:noa/features/programs/services/programs_cloud_service.dart';

final _log = Logger('ProgramRecordEnsurer');

String _colorHex(int color) => '0x${color.toRadixString(16).padLeft(8, '0')}';

/// Django may ignore client-supplied `id` and return a server-generated one.
String resolveProgramIdFromApiResponse(
  Map<String, dynamic> response, {
  required String fallback,
}) {
  final raw = response['id'] ?? response[r'$id'];
  if (raw == null) {
    return fallback;
  }
  final id = raw.toString();
  if (id.isEmpty) {
    return fallback;
  }
  return id;
}

/// Ensures `GET /api/programs/{id}/` exists before node CRUD.
///
/// Node routes return 404 when the parent program document is missing (common
/// if the editor opened before `POST /api/programs/` completed or failed).
Future<String> ensureProgramRecordOnServer({
  required Program program,
  required String? userId,
  required ProgramsCloudService cloud,
  required ProgramsNotifier programsNotifier,
}) async {
  if (userId == null || userId.isEmpty) {
    return program.id;
  }

  try {
    await cloud.getProgram(program.id);
    return program.id;
  } catch (_) {
    _log.info('Program ${program.id} missing on server — creating document');
  }

  final projectJson = program.flnodesProject.isNotEmpty
      ? jsonEncode(MiniAppNodeSecrets.stripProject(program.flnodesProject))
      : null;

  try {
    final created = await cloud.createProgram({
      'id': program.id,
      'userId': userId,
      'name': program.name,
      if (program.description.isNotEmpty) 'description': program.description,
      if (program.icon.isNotEmpty) 'icon': program.icon,
      'color': _colorHex(program.color),
      'active': program.active,
      'favorite': program.favorite,
      'published': program.published,
      'version': program.version.isNotEmpty ? program.version : '1.0.0',
      if (projectJson != null) 'flnodesProject': projectJson,
      'originalAuthorId': userId,
    });

    final serverId = resolveProgramIdFromApiResponse(
      created,
      fallback: program.id,
    );
    if (serverId.isNotEmpty && serverId != program.id) {
      programsNotifier.adoptProgramId(oldId: program.id, newId: serverId);
      _log.info('Program id adopted: ${program.id} → $serverId');
      return serverId;
    }

    _log.info('Program document created: ${program.id}');
    return program.id;
  } catch (e) {
    try {
      await cloud.getProgram(program.id);
      return program.id;
    } catch (_) {
      _log.warning('Failed to ensure program ${program.id} on server: $e');
      rethrow;
    }
  }
}

/// Resolves [programId] from [programsById] and ensures the server record exists.
Future<String> ensureProgramIdOnServer({
  required String programId,
  required String? userId,
  required ProgramsCloudService cloud,
  required ProgramsNotifier programsNotifier,
  required Map<String, Program> programsById,
}) async {
  final program = programsById[programId];
  if (program == null) {
    return programId;
  }
  return ensureProgramRecordOnServer(
    program: program,
    userId: userId,
    cloud: cloud,
    programsNotifier: programsNotifier,
  );
}
