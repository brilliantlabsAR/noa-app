part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Quota and cloud refusals, node failures and node checks.
extension on SimpleProgramExecutor {
  /// First LLM / image-gen node in [nodeIds] when the daily quota is used up.
  SimpleNode? _quotaBlockedCloudAiNode(
    List<String> nodeIds,
    SimpleGraph graph,
  ) {
    if (!isOverDailyQuota(quota: ref.read(quotaNotifierProvider))) {
      return null;
    }
    final byId = graph.byId;
    for (final id in nodeIds) {
      final node = byId[id];
      if (node != null &&
          NodeExecuteType.isPrimaryCloudAi(node.type, node.config)) {
        return node;
      }
    }
    return null;
  }

  /// Cloud STT / TTS keep their soft error result; a 402 still shows the
  /// limit dialog and blocks the client until the reset.
  void _noteQuotaRefusal(Object error) {
    if (!isQuotaExceededApiError(error)) {
      return;
    }
    ref.read(quotaNotifierProvider.notifier).markExceeded();
    unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true));
  }

  /// A quota refusal (402, or the older 200 + `quota_exceeded`) also blocks
  /// the client until the reset.
  NodeExecutionFailedException _quotaRefusal(SimpleNode node) {
    ref.read(quotaNotifierProvider.notifier).markExceeded();
    unawaited(SubscriptionLimitPrompt.showIfNeeded(ref.read, force: true));
    final label = node.label.trim().isNotEmpty ? node.label.trim() : node.type;
    return NodeExecutionFailedException(
      nodeId: node.id,
      message: '$label — $_quotaReachedMessage',
    );
  }

  /// Hard-fail soft result maps that use `status: error` (TTS/STT pattern).
  void _throwIfNodeResultError(SimpleNode node, dynamic result) {
    if (result is! Map) {
      return;
    }
    final status = result['status']?.toString();
    if (status != 'error') {
      return;
    }
    final detail = (result['detail'] ?? result['message'] ?? '')
        .toString()
        .trim();
    final label = node.label.trim().isNotEmpty ? node.label.trim() : node.type;
    final message = detail.isNotEmpty
        ? '$label — $detail'
        : '$label failed. Open the step and try again.';
    throw NodeExecutionFailedException(nodeId: node.id, message: message);
  }

  String _humanizeNodeFailure(SimpleNode node, Object error) {
    final raw = error.toString().toLowerCase();
    final label = node.label.trim().isNotEmpty ? node.label.trim() : node.type;
    if (raw.contains('gatt_write_request_busy') ||
        raw.contains('writecharacteristic') ||
        raw.contains('prior command is not finished')) {
      return '$label — Glasses were busy. Wait a moment and run again.';
    }
    if (raw.contains('brilliantbluetoothexception') ||
        raw.contains('bluetooth')) {
      return '$label — Could not talk to your glasses. Check the connection and try again.';
    }
    final detail = error.toString().trim();
    if (detail.isEmpty) {
      return '$label failed. Open the step and try again.';
    }
    if (detail.length > 180) {
      return '$label — Something went wrong. Try running again.';
    }
    return '$label — $detail';
  }

  /// Logs resolved upstream slots for debugging wiring issues.
  Map<String, String> _describeNodeInputs(
    SimpleNode node,
    Map<String, dynamic> context,
  ) {
    const slotKeys = [
      'inputPath',
      'imageInputPath',
      'audioInputPath',
      'textInputPath',
      'text',
    ];
    final out = <String, String>{};
    for (final key in slotKeys) {
      if (!node.config.containsKey(key)) {
        continue;
      }
      final raw = node.config[key];
      if (raw == null || raw.toString().trim().isEmpty) {
        continue;
      }
      final resolved = raw is String && raw.contains('{{')
          ? _resolveVariables(raw, context)
          : NodeResultMedia.resolveConfigSlot(
              raw,
              context,
              lookupPath: _resolvePath,
            );
      out[key] = MiniAppLog.summarizeSlot(resolved);
    }
    return out;
  }

  Uint8List? _latestBinaryFromExecutionResults(
    Uint8List? Function(dynamic value) extract,
  ) {
    for (final id in _executionResults.keys.toList().reversed) {
      final bytes = extract(_executionResults[id]);
      if (bytes != null) {
        return bytes;
      }
    }
    return null;
  }

  List<String> _planSteps(SimpleGraph graph, List<String> order) {
    return order.map((id) {
      final node = graph.byId[id];
      if (node == null) {
        return id.length <= 8 ? id : id.substring(id.length - 8);
      }
      final label = node.label.trim();
      if (label.isNotEmpty) {
        return '$label(${node.type})';
      }
      return node.type;
    }).toList();
  }

  dynamic _resolveSlotValue(dynamic slotRaw, Map<String, dynamic> context) {
    if (slotRaw is String && slotRaw.contains('{{')) {
      return _resolveVariables(slotRaw, context);
    }
    return NodeResultMedia.resolveConfigSlot(
      slotRaw,
      context,
      lookupPath: _resolvePath,
    );
  }

  /// When a dotted template path misses (e.g. `body.title`), extract readable
  /// text from the root saveAs object (`body.message`, `rawBody`, …).
  String _resolvePlayMediaTextFallback(
    dynamic textKeyRaw,
    Map<String, dynamic> context,
  ) {
    if (textKeyRaw is! String || !textKeyRaw.contains('{{')) {
      return '';
    }
    final match = RegExp(r'^\{\{([^}]+)\}\}$').firstMatch(textKeyRaw.trim());
    if (match == null) {
      return '';
    }
    final parts = match.group(1)!.trim().split('.');
    if (parts.isEmpty) {
      return '';
    }
    final rootKey = parts[0];
    if (!context.containsKey(rootKey)) {
      return '';
    }
    final root = context[rootKey];
    final text = NodeResultMedia.extractDisplayText(root);
    if (text.isNotEmpty) {
      return text;
    }
    final rawBody = _resolvePath('$rootKey.rawBody', context);
    if (rawBody is String && rawBody.trim().isNotEmpty) {
      return rawBody.trim();
    }
    return '';
  }

  /// Validate node execution requirements
  void _validateNodeExecution(SimpleNode node, Map<String, dynamic> context) {
    final nodeType = node.type;
    final category = node.config[NodeFieldKeys.category];

    // Check device availability for device control nodes
    if (_isDeviceControlNode(nodeType) && !_isDeviceAvailable()) {
      throw Exception('Device not available for $nodeType operation');
    }

    // Validate required configuration
    final requiredConfig = _getRequiredConfig(category ?? nodeType);
    for (final configKey in requiredConfig) {
      if (!node.config.containsKey(configKey) ||
          node.config[configKey] == null ||
          node.config[configKey].toString().isEmpty) {
        throw Exception(
          'Missing required configuration: $configKey for node type $nodeType',
        );
      }
    }
  }

  /// Check if node is a device control node
  bool _isDeviceControlNode(String nodeType) {
    return [
      NodeTypeIds.deviceControl,
      ...LegacyNodeTypeIds.deviceControlLike,
    ].contains(nodeType);
  }
}
