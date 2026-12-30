part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Routing a node to local, cloud or webhook execution.
extension on SimpleProgramExecutor {
  /// Route execution to appropriate executor based on node type
  Future<Map<String, dynamic>> _routeExecution(
    SimpleNode node,
    Map<String, dynamic> context,
    String programId,
    String userId, [
    _CancelToken? cancelToken,
  ]) async {
    final catalogType = NodeExecuteType.catalog(node.type, node.config);
    final effectiveNode = catalogType == node.type
        ? node
        : node.copyWith(type: catalogType);
    if (catalogType == NodeTypeIds.webhookTrigger) {
      return _waitForWebhookTrigger(node, programId, cancelToken);
    }
    final isLocalExecution = _shouldExecuteLocally(catalogType);

    if (isLocalExecution) {
      _log.info('Executing node ${node.id} locally ($catalogType)');
      return await _executeLocally(effectiveNode, context, cancelToken);
    } else {
      _log.info('Executing node ${node.id} on cloud ($catalogType)');
      return await _executeOnCloud(
        effectiveNode,
        context,
        programId,
        userId,
        cancelToken,
      );
    }
  }

  int _webhookTriggerIndex(List<String> order, SimpleGraph graph) {
    return order.indexWhere((id) {
      return graph.byId[id]?.type == NodeTypeIds.webhookTrigger;
    });
  }

  void _resetExecutionFromIndex(
    List<String> order,
    int fromIndex,
    SimpleGraph graph,
  ) {
    final results = ref.read(simpleExecutionResultsProvider.notifier);
    for (var i = fromIndex; i < order.length; i++) {
      final id = order[i];
      _executionResults.remove(id);
      results.clearForNode(id);
      final node = graph.byId[id];
      if (node == null) {
        continue;
      }
      final configured = node.config[NodeFieldKeys.saveAs]?.toString().trim();
      final saveAs = (configured != null && configured.isNotEmpty)
          ? configured
          : _defaultSaveAsForType(node.type);
      if (saveAs != null && saveAs.isNotEmpty) {
        _globalContext.remove(saveAs);
      }
      for (final key in NodeCapabilityCatalog.outputKeysFor(node)) {
        if (key.isNotEmpty) {
          _globalContext.remove(key);
        }
      }
    }
  }

  /// Determine if a node should be executed locally or on cloud
  bool _shouldExecuteLocally(String nodeType) {
    switch (nodeType) {
      // Device control nodes - always local
      case NodeTypeIds.deviceControl:
      case LegacyNodeTypeIds.camera:
      case LegacyNodeTypeIds.microphone:
      case LegacyNodeTypeIds.imu:
        return true;

      case NodeTypeIds.saveFile:
        return true;

      case NodeTypeIds.pickFile:
        return true;

      case NodeTypeIds.teleprompter:
      case NodeTypeIds.liveCaptions:
      case NodeTypeIds.liveTranslator:
        return true;

      case NodeTypeIds.tts:
        return true;

      // Speech-to-text always runs on-device (Whisper model). Never cloud.
      case NodeTypeIds.stt:
        return true;

      // Image caption always runs on-device (local VLM). Never cloud.
      case NodeTypeIds.caption:
        return true;

      case NodeTypeIds.playMedia:
        return true;

      // HTTP operations - route to cloud for security and reliability
      case NodeTypeIds.httpApi:
      case NodeTypeIds.n8n:
        return true;

      case NodeTypeIds.webhookTrigger:
        return true;

      // Primary cloud AI — all other legacy AI types normalize here
      case NodeTypeIds.noaAi:
      case NodeTypeIds.aiImageEdit:
        return false;

      // Deprecated AI ids still in backend schema — cloud after normalize
      case NodeTypeIds.aiText:
      case NodeTypeIds.aiImage:
      case NodeTypeIds.aiTranslate:
      case NodeTypeIds.aiTool:
        return false;

      // Default to cloud for unknown types
      default:
        // By default, execute locally
        return true;
    }
  }

  /// Execute node locally using appropriate local executor
  Future<Map<String, dynamic>> _executeLocally(
    SimpleNode node,
    Map<String, dynamic> context, [
    _CancelToken? cancelToken,
  ]) async {
    final nodeType = node.type;

    // ── Mic indicator ────────────────────────────────────────────────────────
    // The Halo mic stays live through overlays (VAS only freezes inference),
    // so a mic node just needs the listening hint on the glasses.
    if (_nodeRequiresMicrophone(nodeType)) {
      if (ref.read(deviceControllerProvider).device != null) {
        try {
          await ref
              .read(displayControllerProvider.notifier)
              .sendListeningIndicator();
        } catch (e) {
          // Display-only; never fail the node because glasses BLE was busy.
          _log.warning('[Executor] sendListeningIndicator failed: $e');
        }
      }
    }

    switch (nodeType) {
      // Device control operations
      case NodeTypeIds.deviceControl:
      case LegacyNodeTypeIds.camera:
      case LegacyNodeTypeIds.microphone:
      case LegacyNodeTypeIds.imu:
        return await _deviceExecutor.executeDeviceControl(
          _normalizeDeviceNode(node),
          context,
          isCancelled: cancelToken == null
              ? null
              : () => cancelToken.isCancelled,
        );

      case NodeTypeIds.saveFile:
        return await _dataProcessor.executeSaveFile(node, context);

      case NodeTypeIds.pickFile:
        return await ref.read(simpleFilePickerProvider).executePickFile(node);

      case NodeTypeIds.teleprompter:
        return _executeTeleprompter(node, context, cancelToken);

      case NodeTypeIds.liveCaptions:
      case NodeTypeIds.liveTranslator:
        return _executeLiveCaptions(node, cancelToken);

      case NodeTypeIds.playMedia:
        return _executePlayMedia(node, context);

      case NodeTypeIds.tts:
        return _executeTts(node, context);

      case NodeTypeIds.stt:
        return _executeStt(node, context);

      case NodeTypeIds.caption:
        return _executeCaption(node, context);

      // HTTP operations
      case NodeTypeIds.httpApi:
      case NodeTypeIds.n8n:
        return await _executeHttpLocally(node, context);

      case NodeTypeIds.openclaw:
        return await _executeOpenclaw(node, context);

      default:
        throw Exception('Cannot execute node type $nodeType locally');
    }
  }
}
