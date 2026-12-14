part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Program node mapping, context sanitising and display auto-wiring.
extension on SimpleProgramExecutor {
  // Convert SimpleNode to our ProgramNode model
  ProgramNode _toProgramNode(SimpleNode n) {
    return ProgramNode(
      id: n.id,
      type: _mapType(n.type),
      label: n.label,
      config: n.config,
      position: OffsetJson(n.position.dx, n.position.dy),
    );
  }

  ProgramNodeType _mapType(String type) {
    return programNodeTypeFromCatalog(NodeExecuteType.catalog(type));
  }

  /// Drops wire keys that make the backend treat text maps as multimodal input.
  void _stripNoaAiTextOnlyWireKeys(
    Map<String, dynamic> config, {
    required bool hasAttachments,
  }) {
    if (hasAttachments) {
      return;
    }

    final prompt = config[NodeFieldKeys.prompt]?.toString().trim() ?? '';
    if (prompt.isEmpty) {
      return;
    }

    config.remove(NodeFieldKeys.imageInputPath);
    config.remove(NodeFieldKeys.audioInputPath);

    final inputPath = config[NodeFieldKeys.inputPath]?.toString().trim() ?? '';
    if (inputPath.isEmpty) {
      return;
    }
    if (inputPath.startsWith('__wired_') ||
        inputPath.startsWith('{{') ||
        inputPath.endsWith('Result')) {
      config.remove(NodeFieldKeys.inputPath);
    }
  }

  /// Recursively sanitize context for JSON serialization (removes raw binary).
  Map<String, dynamic> _sanitizeContextForCloud(
    SimpleNode node,
    Map<String, dynamic> context,
  ) {
    final sanitized = _sanitizeContext(context);
    if (node.type != NodeTypeIds.noaAi) {
      return sanitized;
    }
    return _slimContextForNoaAi(sanitized);
  }

  Map<String, dynamic> _sanitizeContext(Map<String, dynamic> context) {
    final sanitized = <String, dynamic>{};
    context.forEach((key, value) {
      if (value is Uint8List) {
        sanitized[key] = '<binary:${value.length}>';
      } else if (value is String &&
          NodeResultMedia.looksLikeEncodedMedia(value)) {
        // An image or recording as base64 text (e.g. a raw cloud reply):
        // the step gets media through attachments, never as context.
        sanitized[key] = '<binary:${value.length}>';
      } else if (value is Map<String, dynamic>) {
        sanitized[key] = _sanitizeContext(value);
      } else if (value is List) {
        sanitized[key] = value.map((e) {
          if (e is Map<String, dynamic>) {
            return _sanitizeContext(e);
          }
          if (e is Uint8List) {
            return '<binary:${e.length}>';
          }
          if (e is String && NodeResultMedia.looksLikeEncodedMedia(e)) {
            return '<binary:${e.length}>';
          }
          return e;
        }).toList();
      } else {
        sanitized[key] = value;
      }
    });
    return sanitized;
  }

  /// Runtime-only display config: prefer upstream image; ignore stale text
  /// bindings to `.output` / wired blobs until the user sets text explicitly.
  void _applyDisplayImageAutoWire(
    Map<String, dynamic> config, {
    required SimpleNode sourceNode,
    required String wireKey,
  }) {
    if (!_isImageOnlySourceNode(sourceNode)) {
      return;
    }
    config['__display_suppress_text'] = true;
    final text = config['text']?.toString() ?? '';
    final textPath = config['textInputPath']?.toString() ?? '';
    final inputPath = config['inputPath']?.toString() ?? '';
    if (_displayTextBindingIsStale(text, wireKey, inputPath) ||
        _displayTextBindingIsStale(textPath, wireKey, inputPath)) {
      config.remove('text');
      config['textInputPath'] = '';
      _log.info(
        'Cleared stale display text binding for image upstream ${sourceNode.label}',
      );
    }
  }

  bool _displayTextBindingIsStale(
    String value,
    String wireKey,
    String inputPath,
  ) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (trimmed == wireKey || trimmed == inputPath) {
      return true;
    }
    if (trimmed.startsWith('__wired_') || trimmed.startsWith('__implicit_')) {
      return true;
    }
    if (trimmed.contains('.output')) {
      return true;
    }
    if (trimmed.startsWith('{{') &&
        trimmed.endsWith('}}') &&
        !trimmed.contains('.data') &&
        !trimmed.contains('.text')) {
      final inner = trimmed.substring(2, trimmed.length - 2).trim();
      if (!inner.contains('.') || inner.endsWith('.output')) {
        return true;
      }
    }
    return false;
  }

  bool _needsImplicitImageWire(dynamic slot, Map<String, dynamic> context) {
    if (_isUnresolvedSlot(slot)) {
      return true;
    }
    final resolved = NodeResultMedia.resolveConfigSlot(
      slot,
      context,
      lookupPath: _resolvePath,
    );
    return NodeResultMedia.extractImageBytes(resolved) == null;
  }
}
