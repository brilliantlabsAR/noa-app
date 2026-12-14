import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/core/constants/realtime_types.dart';
import 'package:noa/services/game/game_inbox_payload.dart';
import 'package:noa/services/messaging/app_message_type_aliases.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'program_node_execution_handler.g.dart';

final _log = Logger('ProgramNodeExecutionHandler');

/// Completes pending cloud node execution waits from WebSocket
/// (`programNodeExecution` / `program_node_execution`).
@Riverpod(keepAlive: true)
ProgramNodeExecutionCoordinator programNodeExecutionCoordinator(Ref ref) {
  return ProgramNodeExecutionCoordinator();
}

class ProgramNodeExecutionResult {
  final String clientRequestId;
  final String? jobRequestId;
  final String? nodeId;
  final String? nodeType;
  final String status;
  final Map<String, dynamic>? result;

  const ProgramNodeExecutionResult({
    required this.clientRequestId,
    required this.status,
    this.jobRequestId,
    this.nodeId,
    this.nodeType,
    this.result,
  });
}

class ProgramNodeExecutionCoordinator {
  final Map<String, Completer<ProgramNodeExecutionResult>> _pending = {};

  Future<ProgramNodeExecutionResult> waitFor({
    required String clientRequestId,
    Duration timeout = const Duration(seconds: 60),
  }) {
    final key = clientRequestId.trim();
    if (key.isEmpty) {
      return Future.error(ArgumentError('clientRequestId is required'));
    }
    final completer = Completer<ProgramNodeExecutionResult>();
    _pending[key] = completer;
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(key);
        throw TimeoutException(
          'Timed out waiting for program node execution: $key',
        );
      },
    );
  }

  bool deliver(Map<String, dynamic> raw) {
    final flat = flattenNotificationFcmData(raw);
    final type = normalizeAppMessageType(flat['type'] as String?);
    if (type != RealtimeAppMessageTypes.programNodeExecution) {
      return false;
    }

    final clientRequestId =
        (flat['clientRequestId'] ?? flat['client_request_id'] ?? '')
            .toString()
            .trim();
    if (clientRequestId.isEmpty) {
      _log.warning('program_node_execution missing clientRequestId');
      return false;
    }

    final result = ProgramNodeExecutionResult(
      clientRequestId: clientRequestId,
      jobRequestId: (flat['jobRequestId'] ?? flat['job_request_id'])
          ?.toString(),
      nodeId: flat['nodeId']?.toString() ?? flat['node_id']?.toString(),
      nodeType: flat['nodeType']?.toString() ?? flat['node_type']?.toString(),
      status: (flat['status'] ?? '').toString(),
      result: flat['result'] is Map
          ? Map<String, dynamic>.from(flat['result'] as Map)
          : null,
    );

    final completer = _pending.remove(clientRequestId);
    if (completer == null) {
      _log.fine(
        'No waiter for program_node_execution clientRequestId=$clientRequestId',
      );
      return false;
    }
    if (!completer.isCompleted) {
      completer.complete(result);
    }
    return true;
  }

  void cancelAll() {
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.completeError(StateError('Node execution wait cancelled'));
      }
    }
    _pending.clear();
  }
}

class ProgramNodeExecutionHandler {
  ProgramNodeExecutionHandler(this._ref);

  final Ref _ref;

  void handle(Map<String, dynamic> data) {
    final delivered = _ref
        .read(programNodeExecutionCoordinatorProvider)
        .deliver(data);
    if (!delivered) {
      _log.fine('program_node_execution had no active waiter');
    }
  }
}
