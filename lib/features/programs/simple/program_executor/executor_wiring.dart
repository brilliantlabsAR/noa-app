part of 'package:noa/features/programs/simple/simple_program_executor.dart';

/// Node results, binary pruning and wired inputs between nodes.
extension on SimpleProgramExecutor {
  void _pruneConsumedBinaryResults(
    String justExecutedId,
    List<String> order,
    SimpleGraph graph,
  ) {
    final executedIndex = order.indexOf(justExecutedId);
    if (executedIndex < 0) {
      return;
    }

    // Do not strip binary while any later node may still read camera/mic bytes.
    final remainingIds = order.sublist(executedIndex + 1);
    for (final id in remainingIds) {
      final node = graph.byId[id];
      if (node != null && _nodeMayNeedUpstreamBinary(node)) {
        return;
      }
    }

    // Build the set of node IDs that have already executed (up to and including
    // justExecutedId in topological order).
    final executedSet = order
        .sublist(0, executedIndex + 1)
        .where(_executionResults.containsKey)
        .toSet();

    for (final candidateId in List<String>.from(executedSet)) {
      if (candidateId == justExecutedId) {
        continue; // Never prune the node we just ran — it's still fresh.
      }
      // Check if every node downstream of candidateId has already executed.
      final downstreamIds = graph.edges
          .where((e) => e.from == candidateId)
          .map((e) => e.to)
          .toSet();
      if (downstreamIds.isEmpty) {
        continue; // Leaf node — nothing downstream, nothing to prune from.
      }
      final allDownstreamDone = downstreamIds.every(executedSet.contains);
      if (!allDownstreamDone) {
        continue;
      }

      // All consumers have run — null out binary fields to free the memory.
      final resultMap = _executionResults[candidateId];
      if (resultMap is Map<String, dynamic>) {
        bool pruned = false;
        for (final key in _binaryKeys) {
          if (resultMap[key] is Uint8List) {
            resultMap[key] = null;
            pruned = true;
          }
        }
        // Also null any other Uint8List values (e.g. implicit wiring data).
        for (final key in List<String>.from(resultMap.keys)) {
          if (resultMap[key] is Uint8List) {
            resultMap[key] = null;
            pruned = true;
          }
        }
        if (pruned) {
          _log.fine(
            '[Memory] Pruned binary data from upstream result: $candidateId',
          );
        }
      }
    }
  }

  /// True when a node may read image/audio produced by an earlier step.
  bool _nodeMayNeedUpstreamBinary(SimpleNode node) {
    switch (node.type) {
      case NodeTypeIds.saveFile:
      case NodeTypeIds.playMedia:
      case NodeTypeIds.stt:
      case NodeTypeIds.transcribe:
      case NodeTypeIds.caption:
      case NodeTypeIds.noaAi:
      case NodeTypeIds.aiImageEdit:
        return true;
      case NodeTypeIds.deviceControl:
        return node.config[NodeFieldKeys.category] ==
            NodeConfigValues.categoryDisplay;
      default:
        return false;
    }
  }

  /// Stores wired upstream data in [context]. Binary payloads are copied as
  /// [Uint8List] so later memory pruning cannot null them out.
  void _pinWiredPayloadInContext(
    Map<String, dynamic> context,
    String key,
    dynamic sourceResult,
  ) {
    if (sourceResult == null) {
      return;
    }
    final image = NodeResultMedia.extractImageBytes(sourceResult);
    if (image != null) {
      context[key] = image;
      return;
    }
    final audio = NodeResultMedia.extractAudioBytes(sourceResult);
    if (audio != null) {
      context[key] = audio;
      return;
    }
    context[key] = sourceResult;
  }

  /// An API / webhook reply can't be predicted before it arrives, so auto-wire
  /// guesses a field (e.g. `{{apiResponse.body.message}}`). When an
  /// auto-filled text slot's field isn't in the real reply, point it at the
  /// most readable field that is. Slots the user picked are never changed.
  SimpleNode _rescueApiTextSlots(
    SimpleNode node,
    SimpleGraph graph,
    Map<String, dynamic> context,
  ) {
    Map<String, dynamic>? newConfig;
    for (final field in NodeCapabilityCatalog.slotFieldsFor(node.type)) {
      if (NodeCapabilityCatalog.slotDataTypeForField(field) !=
          GuidedEditorKeys.slotTypeText) {
        continue;
      }
      final auto = node.config[GuidedEditorKeys.autoSlotsKey];
      if (auto is! List || !auto.contains(field)) {
        continue;
      }
      final inner = RegExp(r'^\{\{([^}]+)\}\}$')
          .firstMatch(node.config[field]?.toString().trim() ?? '')
          ?.group(1);
      if (inner == null) {
        continue;
      }
      final root = inner.split('.').first.trim();
      final reply = context[root];
      if (reply is! Map || !_isApiSaveAs(graph, root)) {
        continue;
      }
      final current = _resolvePath(inner, context);
      if (current != null && current.toString().trim().isNotEmpty) {
        continue;
      }
      final leaf = GraphAutoWireLiveResult.bestTextLeaf(reply);
      if (leaf == null) {
        continue;
      }
      newConfig ??= Map<String, dynamic>.from(node.config);
      newConfig[field] = '{{$root.$leaf}}';
      MiniAppLog.note(
        'WIRE rescue ${node.type} ${_shortId(node.id)}.$field '
        '{{$inner}} not in reply → {{$root.$leaf}}',
      );
    }
    return newConfig == null ? node : node.copyWith(config: newConfig);
  }

  /// Publishes node output under `saveAs` and canonical flat keys (e.g.
  /// `display_result`) so downstream `{{display_result.text}}` templates resolve.
  void _publishNodeResultToContext(
    SimpleNode node,
    Map<String, dynamic> result,
    Map<String, dynamic> context,
  ) {
    final configured = node.config[NodeFieldKeys.saveAs]?.toString().trim();
    final saveAs = (configured != null && configured.isNotEmpty)
        ? configured
        : _defaultSaveAsForType(node.type);
    if (saveAs != null && saveAs.isNotEmpty) {
      context[saveAs] = result;
    }
    for (final key in NodeCapabilityCatalog.outputKeysFor(node)) {
      if (key.isEmpty) {
        continue;
      }
      context[key] = result;
    }
  }

  Future<SimpleNode> _resolveWiredInputs(
    SimpleNode node,
    SimpleGraph graph,
    Map<String, dynamic> executionResults,
    Map<String, dynamic> context,
  ) async {
    // Clone config to avoid mutating original
    final newConfig = Map<String, dynamic>.from(node.config);
    bool configChanged = false;
    // A slot the user cleared or picked stays as they left it.
    bool mayFill(String field) =>
        SlotOwnership.runtimeMayFill(node.config, field);

    // Check for incoming edges to specific ports
    // Only 'saveFile' and 'input_data' port for now, can be generalized based on register.dart
    // However, since we don't have easy access to register.dart templates here without circular deps
    // or complex lookup, we'll hardcode the behavior for known ports or check "inputPath" field.

    // Logic: If 'inputPath' is empty, check if there's a wire to 'input_data' port
    final inputPath = newConfig[NodeFieldKeys.inputPath]?.toString();
    if (inputPath == null || inputPath.isEmpty) {
      // Find all edges connected to this node
      final incomingEdges = graph.edges.where((e) => e.to == node.id).toList();
      _log.fine(
        'DEBUG: Node ${node.id} has ${incomingEdges.length} incoming edges to ports: ${incomingEdges.map((e) => e.toPort).join(", ")}',
      );

      for (final edge in incomingEdges) {
        _log.fine('DEBUG: Processing edge from ${edge.from} to ${edge.toPort}');
        final sourceResult = executionResults[edge.from];
        if (sourceResult == null) {
          _log.warning(
            'DEBUG: Source result is NULL for node ${edge.from}. Skipping.',
          );
          continue;
        }

        final autoKey = '__wired_${edge.from}_to_${node.id}_${edge.toPort}';
        _pinWiredPayloadInContext(context, autoKey, sourceResult);

        // Map port to specific config key
        if (edge.toPort == NodePortIds.inputData ||
            edge.toPort == NodePortIds.input) {
          final isDisplayNode =
              node.type == NodeTypeIds.deviceControl &&
              node.config[NodeFieldKeys.category] ==
                  NodeConfigValues.categoryDisplay;

          // Display wired from image-producing nodes should prefer image slot.
          if (isDisplayNode) {
            try {
              final sourceNode = graph.nodes.firstWhere(
                (n) => n.id == edge.from,
              );
              final producesImage =
                  sourceNode.type == NodeTypeIds.aiImageEdit ||
                  sourceNode.type == LegacyNodeTypeIds.addCameraPhoto ||
                  sourceNode.type == LegacyNodeTypeIds.cameraInput ||
                  sourceNode.type.contains('camera') ||
                  (sourceNode.type == NodeTypeIds.deviceControl &&
                      sourceNode.config[NodeFieldKeys.category] ==
                          NodeConfigValues.categoryCamera) ||
                  NodeResultMedia.extractImageBytes(sourceResult) != null;
              if (producesImage && mayFill(NodeFieldKeys.imageInputPath)) {
                newConfig[NodeFieldKeys.imageInputPath] = autoKey;
                _applyDisplayImageAutoWire(
                  newConfig,
                  sourceNode: sourceNode,
                  wireKey: autoKey,
                );
                configChanged = true;
                _log.info(
                  'Auto-wired display image input from ${sourceNode.type}',
                );
              }
            } catch (e) {
              _log.warning('Display image auto-wire failed: $e');
            }
          }

          var skipInputPathWire = false;

          // If it's a multimodal node and we're wiring to 'input',
          // check the source node type to decide if it's image or audio
          if (node.type == NodeTypeIds.noaAi) {
            try {
              final sourceNode = graph.nodes.firstWhere(
                (n) => n.id == edge.from,
              );
              _log.info(
                'Auto-wiring DEBUG: Source Node ID: ${sourceNode.id}, Type: ${sourceNode.type}',
              );

              bool isCamera =
                  sourceNode.type == LegacyNodeTypeIds.addCameraPhoto ||
                  sourceNode.type == LegacyNodeTypeIds.cameraInput ||
                  sourceNode.type.contains('camera') ||
                  sourceNode.type.contains('image');

              if (!isCamera && sourceNode.type == NodeTypeIds.deviceControl) {
                final category = sourceNode.config[NodeFieldKeys.category];
                if (category == NodeConfigValues.categoryCamera) {
                  isCamera = true;
                }
              }

              bool isAudio =
                  sourceNode.type == LegacyNodeTypeIds.audioRecording ||
                  sourceNode.type == LegacyNodeTypeIds.microphoneInput ||
                  sourceNode.type.contains('audio') ||
                  sourceNode.type.contains('mic');

              if (!isAudio && sourceNode.type == NodeTypeIds.deviceControl) {
                final category = sourceNode.config[NodeFieldKeys.category];
                if (category == NodeConfigValues.categoryMicrophone) {
                  isAudio = true;
                }
              }

              if (isCamera) {
                if (mayFill(NodeFieldKeys.imageInputPath)) {
                  newConfig[NodeFieldKeys.imageInputPath] = autoKey;
                  _log.info('Auto-wired image input from ${sourceNode.type}');
                }
              } else if (isAudio) {
                if (mayFill(NodeFieldKeys.audioInputPath)) {
                  newConfig[NodeFieldKeys.audioInputPath] = autoKey;
                  _log.info('Auto-wired audio input from ${sourceNode.type}');
                }
              } else if (NodeExecuteType.producesTextOutput(
                sourceNode.type,
                sourceNode.config,
              )) {
                skipInputPathWire = true;
                _log.info(
                  'Auto-wired text-only input from ${sourceNode.type} '
                  '(skipping image/audio/inputPath slots)',
                );
              } else {
                if (NodeResultMedia.extractImageBytes(sourceResult) != null &&
                    mayFill(NodeFieldKeys.imageInputPath)) {
                  newConfig[NodeFieldKeys.imageInputPath] = autoKey;
                  _log.info('Auto-wired image input from ${sourceNode.type}');
                }
                if (NodeResultMedia.extractAudioBytes(sourceResult) != null &&
                    mayFill(NodeFieldKeys.audioInputPath)) {
                  newConfig[NodeFieldKeys.audioInputPath] = autoKey;
                  _log.info('Auto-wired audio input from ${sourceNode.type}');
                }
              }
            } catch (e) {
              _log.warning('Could not resolve source node for auto-wiring: $e');
            }
          }
          if (node.type == NodeTypeIds.tts ||
              node.type == NodeTypeIds.teleprompter ||
              node.type == LegacyNodeTypeIds.textToSpeech) {
            if (mayFill(NodeFieldKeys.textInputPath)) {
              newConfig[NodeFieldKeys.textInputPath] = autoKey;
            }
          } else if (node.type == NodeTypeIds.stt ||
              node.type == NodeTypeIds.transcribe ||
              node.type == LegacyNodeTypeIds.whisperStt) {
            if (mayFill(NodeFieldKeys.audioInputPath)) {
              newConfig[NodeFieldKeys.audioInputPath] = autoKey;
            }
          } else if (node.type == NodeTypeIds.caption) {
            try {
              final sourceNode = graph.nodes.firstWhere(
                (n) => n.id == edge.from,
              );
              if (NodeExecuteType.producesImageOutput(
                    sourceNode.type,
                    sourceNode.config,
                  ) &&
                  mayFill(NodeFieldKeys.imageInputPath)) {
                newConfig[NodeFieldKeys.imageInputPath] = autoKey;
                _log.info(
                  'Auto-wired caption image input from ${sourceNode.type}',
                );
              }
            } catch (e) {
              _log.warning('Caption image auto-wire failed: $e');
            }
          }
          if (!skipInputPathWire && mayFill(NodeFieldKeys.inputPath)) {
            newConfig[NodeFieldKeys.inputPath] = autoKey;
          }
          configChanged = true;
          _log.fine('Auto-wired input for node ${node.id} from ${edge.from}');
        } else if (edge.toPort == NodePortIds.imageInput &&
            mayFill(NodeFieldKeys.imageInputPath)) {
          newConfig[NodeFieldKeys.imageInputPath] = autoKey;
          configChanged = true;
          _log.info(
            'Auto-wired image input for node ${node.id} from ${edge.from}',
          );
        } else if (edge.toPort == NodePortIds.audioInput &&
            mayFill(NodeFieldKeys.audioInputPath)) {
          newConfig[NodeFieldKeys.audioInputPath] = autoKey;
          configChanged = true;
          _log.info(
            'Auto-wired audio input for node ${node.id} from ${edge.from}',
          );
        }
      }
    }

    // --- IMPLICIT WIRING FALLBACK for Multimodal Nodes & Play Media & Display ---
    // If the graph enforcement dropped edges (linearization), we scan the execution history
    // for relevant results (Camera/Audio/Text) that might be "upstream" but not directly connected.
    final isMultimodal =
        node.type == NodeTypeIds.noaAi ||
        node.type == NodeTypeIds.aiImageEdit ||
        node.type == NodeTypeIds.playMedia;
    final isDisplay =
        (node.type == NodeTypeIds.deviceControl &&
            node.config[NodeFieldKeys.category] ==
                NodeConfigValues.categoryDisplay) ||
        node.type == LegacyNodeTypeIds.frameDisplay ||
        node.type == NodeTypeIds.playMedia;

    if ((isMultimodal || isDisplay) &&
        (newConfig[NodeFieldKeys.text] == null ||
            newConfig[NodeFieldKeys.text].toString().isEmpty ||
            (isMultimodal &&
                (newConfig[NodeFieldKeys.imageInputPath] == null ||
                    newConfig[NodeFieldKeys.audioInputPath] == null)))) {
      _log.fine(
        'DEBUG: Scanning for implicit multimodal/display inputs for ${node.id}',
      );

      // Scan recent execution results (reverse order to get closest nodes)
      final reversedIds = executionResults.keys.toList().reversed;
      // Slots the user cleared or picked are never filled here.
      // An empty photo slot on a "Use My Avatar" step means avatar only; the
      // backend adds the avatar, so no earlier photo is pulled in here.
      final avatarOnly =
          node.config[NodeFieldKeys.useAvatar] == true &&
          !_isSlotFilled(node.config[NodeFieldKeys.imageInputPath]);
      bool wantsImage() =>
          !avatarOnly &&
          mayFill(NodeFieldKeys.imageInputPath) &&
          _needsImplicitImageWire(
            newConfig[NodeFieldKeys.imageInputPath],
            context,
          );
      bool wantsAudio() =>
          mayFill(NodeFieldKeys.audioInputPath) &&
          _isUnresolvedSlot(newConfig[NodeFieldKeys.audioInputPath]);
      bool wantsText() =>
          mayFill(NodeFieldKeys.text) &&
          mayFill(NodeFieldKeys.textInputPath) &&
          (newConfig[NodeFieldKeys.text] == null ||
              newConfig[NodeFieldKeys.text].toString().isEmpty) &&
          (newConfig[NodeFieldKeys.textInputPath] == null ||
              newConfig[NodeFieldKeys.textInputPath].toString().isEmpty);

      for (final id in reversedIds) {
        // Stop if we filled all checks
        bool allFilled = true;
        if (isMultimodal && (wantsImage() || wantsAudio())) {
          allFilled = false;
        }
        if (isDisplay) {
          final hasImage = !_needsImplicitImageWire(
            newConfig[NodeFieldKeys.imageInputPath],
            context,
          );
          final hasText =
              (newConfig[NodeFieldKeys.text] != null &&
                  newConfig[NodeFieldKeys.text].toString().isNotEmpty) ||
              (newConfig[NodeFieldKeys.textInputPath] != null &&
                  newConfig[NodeFieldKeys.textInputPath].toString().isNotEmpty);
          if (!hasImage && !hasText && (wantsImage() || wantsText())) {
            allFilled = false;
          }
        }
        if (allFilled) {
          break;
        }
        final sourceNode = graph.byId[id];
        if (sourceNode == null) {
          continue;
        }

        // Image — only wire when upstream result actually contains bytes
        // (avoids picking aiImageEdit / noaAi envelopes with no media).
        if (isMultimodal && wantsImage()) {
          final imageBytes = NodeResultMedia.extractImageBytes(
            executionResults[id],
          );
          if (imageBytes != null) {
            final key = '__implicit_img_${id}_to_${node.id}';
            context[key] = imageBytes;
            newConfig[NodeFieldKeys.imageInputPath] = key;
            configChanged = true;
            MiniAppLog.note(
              'WIRE img ${sourceNode.type} ${_shortId(id)} → ${node.type} '
              '${_shortId(node.id)}.imageInputPath',
            );
            continue;
          }
        }

        // Audio — same rule: must have real audio bytes in the result.
        if (isMultimodal && wantsAudio()) {
          final audioBytes = NodeResultMedia.extractAudioBytes(
            executionResults[id],
          );
          if (audioBytes != null) {
            final key = '__implicit_audio_${id}_to_${node.id}';
            context[key] = audioBytes;
            newConfig[NodeFieldKeys.audioInputPath] = key;
            configChanged = true;
            MiniAppLog.note(
              'WIRE audio ${sourceNode.type} ${_shortId(id)} → ${node.type} '
              '${_shortId(node.id)}.audioInputPath',
            );
            continue;
          }
        }

        // Display image
        if (isDisplay && wantsImage()) {
          final imageBytes = NodeResultMedia.extractImageBytes(
            executionResults[id],
          );
          if (imageBytes != null) {
            final key = '__implicit_img_${id}_to_${node.id}';
            context[key] = imageBytes;
            newConfig[NodeFieldKeys.imageInputPath] = key;
            _applyDisplayImageAutoWire(
              newConfig,
              sourceNode: sourceNode,
              wireKey: key,
            );
            configChanged = true;
            MiniAppLog.note(
              'WIRE display-img ${sourceNode.type} ${_shortId(id)} → '
              '${node.type} ${_shortId(node.id)}.imageInputPath',
            );
            continue;
          }
        }

        // Check for Text (for Display / PlayMedia nodes)
        if (isDisplay && wantsText()) {
          final bool isTextSource = NodeExecuteType.producesTextOutput(
            sourceNode.type,
            sourceNode.config,
          );
          final saveAs = sourceNode.config[NodeFieldKeys.saveAs]?.toString();
          final isJsonTextSource =
              NodeExecuteType.producesJsonTextOutput(sourceNode.type) &&
              saveAs != null &&
              saveAs.isNotEmpty;

          if (isTextSource || isJsonTextSource) {
            final key = isJsonTextSource
                ? saveAs
                : ((saveAs != null && saveAs.isNotEmpty) ? saveAs : id);

            if (isJsonTextSource) {
              newConfig[NodeFieldKeys.textInputPath] =
                  GraphAutoWireLiveResult.staticTextTemplate(
                    nodeType: sourceNode.type,
                    saveAs: saveAs,
                  ) ??
                  '{{$key.body.title}}';
            } else {
              newConfig[NodeFieldKeys.text] = '{{$key}}';
            }
            configChanged = true;
            MiniAppLog.note(
              'WIRE text ${sourceNode.type} ${_shortId(id)} → ${node.type} '
              '${_shortId(node.id)}.${isJsonTextSource ? 'textInputPath' : 'text'} '
              '{{$key}}',
            );
          }
        }
      }
    }

    // saveFile: pick the most recent upstream binary (mic/camera) only when the
    // slot is truly empty. Do NOT treat {{transcript}} / {{saveAs}} templates as
    // empty — that wrongly overwrote text saves with mic WAV bytes.
    final saveInputRaw = newConfig[NodeFieldKeys.inputPath];
    final saveInputEmpty =
        saveInputRaw == null ||
        (saveInputRaw is String && saveInputRaw.trim().isEmpty);
    if (node.type == NodeTypeIds.saveFile && saveInputEmpty) {
      for (final id in executionResults.keys.toList().reversed) {
        final sourceNode = graph.byId[id];
        if (sourceNode == null) {
          continue;
        }
        final result = executionResults[id];
        final hasBinary =
            NodeResultMedia.extractAudioBytes(result) != null ||
            NodeResultMedia.extractImageBytes(result) != null;
        if (!hasBinary) {
          continue;
        }
        final key = '__implicit_save_${id}_to_${node.id}';
        _pinWiredPayloadInContext(context, key, result);
        newConfig[NodeFieldKeys.inputPath] = key;
        configChanged = true;
        _log.fine(
          'Implicitly wired saveFile input from $id (${sourceNode.type})',
        );
        break;
      }
    }

    if (configChanged) {
      return node.copyWith(config: newConfig);
    }
    return node;
  }
}
