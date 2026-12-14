import 'package:noa/models/records/agent.dart';

/// Maps `GET /api/pref/agents/` rows to [AgentRecord].
Map<String, dynamic> normalizeAgentPrefRow(Map<String, dynamic> row) {
  return {
    r'$id': row['id'].toString(),
    'name': row['name'].toString(),
    'description': row['description']?.toString(),
    'isDefault': row['is_default'] == true,
    'isActive': row['is_active'] != false,
    r'$createdAt': '',
    r'$updatedAt': '',
  };
}

AgentRecord agentRecordFromPrefRow(Map<String, dynamic> row) {
  return AgentRecord.fromJson(normalizeAgentPrefRow(row));
}
