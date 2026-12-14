import 'package:noa/core/storage/mini_app_node_secrets.dart';
import 'package:noa/models/records/program_nodes.dart';

/// Node maps for `PUT /api/programs/{id}/version/` ([_replace_program_nodes]),
/// without phone-only secrets.
List<Map<String, dynamic>> programNodesToPublishPayload(
  List<ProgramNodes> nodes,
) {
  return nodes.map((n) => MiniAppNodeSecrets.stripNodeMap(n.toMap())).toList();
}

/// Extracts embedded graph nodes from flnodes project JSON, if present.
List<Map<String, dynamic>>? nodesFromFlnodesProject(
  Map<String, dynamic>? flnodesProject,
) {
  if (flnodesProject == null || flnodesProject.isEmpty) {
    return null;
  }
  final embedded = flnodesProject['nodes'];
  if (embedded is! List || embedded.isEmpty) {
    return null;
  }
  final out = <Map<String, dynamic>>[];
  for (final item in embedded) {
    if (item is Map) {
      out.add(MiniAppNodeSecrets.stripNodeMap(Map<String, dynamic>.from(item)));
    }
  }
  return out.isEmpty ? null : out;
}
