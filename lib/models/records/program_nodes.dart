import 'dart:convert';

import 'package:noa/core/utils/case_normalize.dart';

// Legacy schema record (migrated to Django REST).

class ProgramNodes {
  String userId;
  String programId;
  String nodeId;
  String idName;
  String type;
  String? label;
  String? noaConfig;
  double? x;
  double? y;
  String? connections;
  String? ports;
  String? fields;
  String? state;
  String? offset;

  ProgramNodes({
    required this.userId,
    required this.programId,
    required this.nodeId,
    required this.idName,
    required this.type,
    this.label,
    this.noaConfig,
    this.x,
    this.y,
    this.connections,
    this.ports,
    this.fields,
    this.state,
    this.offset,
  });

  factory ProgramNodes.fromMap(Map<String, dynamic> map) {
    final rawType = map['type']?.toString() ?? '';
    final rawIdName = map['idName']?.toString() ?? '';
    return ProgramNodes(
      userId: map['userId'].toString(),
      programId: map['programId'].toString(),
      nodeId: map['nodeId'].toString(),
      idName: CaseNormalize.normalizeNodeType(
        rawIdName.isNotEmpty ? rawIdName : rawType,
      ),
      type: CaseNormalize.normalizeNodeType(rawType),
      label: map['label']?.toString(),
      noaConfig: _noaConfigFromApi(map['noaConfig']),
      x: (map['x'] as num?)?.toDouble(),
      y: (map['y'] as num?)?.toDouble(),
      connections: map['connections']?.toString(),
      ports: map['ports']?.toString(),
      fields: map['fields']?.toString(),
      state: map['state']?.toString(),
      offset: map['offset']?.toString(),
    );
  }

  static String? _noaConfigFromApi(dynamic raw) {
    if (raw == null) {
      return null;
    }
    if (raw is String) {
      return raw.isEmpty ? null : raw;
    }
    if (raw is Map) {
      return jsonEncode(raw);
    }
    return raw.toString();
  }

  Map<String, dynamic> toMap() {
    return {
      'userId': userId,
      'programId': programId,
      'nodeId': nodeId,
      'idName': idName,
      'type': type,
      'label': label,
      'noaConfig': noaConfig,
      'x': x,
      'y': y,
      'connections': connections,
      'ports': ports,
      'fields': fields,
      'state': state,
      'offset': offset,
    };
  }
}
