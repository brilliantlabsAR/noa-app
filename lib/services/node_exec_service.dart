import 'dart:developer' as dev;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noa/core/api/repositories/programs_api_repository.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';
import 'package:noa/features/programs/models/program_models.dart';

final nodeExecServiceProvider = Provider<NodeExecService>((ref) {
  return NodeExecService(ref.watch(programsApiRepositoryProvider));
});

/// Runs program nodes via `POST /api/programs/{id}/nodes/{node_id}/execute/`.
///
/// Do not use `POST /api/programs/{id}/nodes/{node_id}/` — that is a CRUD
/// update, not execution.
class NodeExecService {
  final ProgramsApiRepository _programsApi;

  NodeExecService(this._programsApi);

  Future<Map<String, dynamic>> execNode({
    required ProgramNode node,
    required String catalogType,
    required Map<String, dynamic> context,
    required String programId,
    required String userId,
    Map<String, dynamic>? attachments,
  }) async {
    if (kDebugMode) {
      dev.log(
        'NodeExec execute node ${node.id} type=$catalogType ($programId)',
        name: 'NodeExecService',
      );
    }

    final payload = <String, dynamic>{
      'node': buildExecuteNodeJson(node, catalogType),
      'context': context,
      'programId': programId,
      'userId': userId,
      if (attachments != null) 'attachments': attachments,
    };

    return _programsApi.executeNode(
      programId: programId,
      nodeId: node.id,
      body: payload,
    );
  }

  Future<Map<String, dynamic>> logNodeExecutionRaw({
    required String programId,
    required String userId,
    required String nodeId,
    String? idName,
    String? catalogType,
    Map<String, dynamic>? input,
    Map<String, dynamic>? output,
    String? executionId,
    String status = 'succeeded',
  }) async {
    final resolvedType = NodeExecuteType.catalog(catalogType ?? idName);
    final body = <String, dynamic>{
      'userId': userId,
      'programId': programId,
      if (executionId != null && executionId.isNotEmpty)
        'executionId': executionId,
      'node': {'id': nodeId, 'idName': resolvedType, 'type': resolvedType},
      if (input != null) 'context': input,
      if (output != null) 'result': output,
      'status': status,
    };

    return _programsApi.postNode(
      programId: programId,
      nodeId: nodeId,
      body: body,
    );
  }
}

/// Maps catalog node id → legacy [ProgramNodeType] for the editor model only.
/// Execute payloads always use [catalogType] via [buildExecuteNodeJson].
ProgramNodeType programNodeTypeFromCatalog(String catalogType) {
  final type = NodeExecuteType.catalog(catalogType);
  return switch (type) {
    'httpApi' => ProgramNodeType.externalApi,
    'noaAi' => ProgramNodeType.aiHandleMultimodal,
    'aiImageEdit' => ProgramNodeType.aiImageEdit,
    'aiTranslate' => ProgramNodeType.aiTranslate,
    'aiTool' => ProgramNodeType.aiHandleTool,
    'transcribe' => ProgramNodeType.transcribe,
    'deviceControl' => ProgramNodeType.deviceControl,
    'playMedia' => ProgramNodeType.playMedia,
    _ => ProgramNodeType.aiCommand,
  };
}

/// Execute API expects catalog ids (`noaAi`, `aiImage`, …), not legacy
/// [ProgramNodeType] enum names (`aiHandleMultimodal`, …).
Map<String, dynamic> buildExecuteNodeJson(
  ProgramNode node,
  String catalogType,
) {
  final body = Map<String, dynamic>.from(node.toJson());
  body['type'] = catalogType.trim();
  body['config'] = executeConfigWithoutBytes(node.config);
  return body;
}

/// Media slots whose bytes travel in the execute `attachments`. The server
/// reads only short string values from these keys.
const Set<String> _mediaSlotKeys = {
  NodeFieldKeys.audioInputPath,
  NodeFieldKeys.imageInputPath,
  NodeFieldKeys.inputPath,
};

/// [config] without media bytes.
///
/// A pure template such as `{{Microphone.audioBytes}}` resolves to the bytes
/// themselves. Sent in `node.config`, JSON turns them into an int array,
/// several times the size of the base64 attachment that already carries them,
/// which pushes recordings past the request size limit.
@visibleForTesting
Map<String, dynamic> executeConfigWithoutBytes(Map<String, dynamic> config) {
  final out = <String, dynamic>{};
  config.forEach((key, value) {
    if (value is Uint8List) {
      return;
    }
    if (_mediaSlotKeys.contains(key) && _isByteValue(value)) {
      return;
    }
    out[key] = _withoutBytes(value);
  });
  return out;
}

/// Bytes in a form other than [Uint8List]: a plain int list, or a broken
/// `"[82, 73, …]"` string from `List.toString()`.
bool _isByteValue(Object? value) {
  if (value is String) {
    return NodeResultMedia.isSerializedByteListPath(value);
  }
  return value is List && value.isNotEmpty && value.every((e) => e is int);
}

dynamic _withoutBytes(dynamic value) {
  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((k, v) {
      if (v is! Uint8List) {
        out[k.toString()] = _withoutBytes(v);
      }
    });
    return out;
  }
  if (value is List) {
    return [
      for (final e in value)
        if (e is! Uint8List) _withoutBytes(e),
    ];
  }
  return value;
}
