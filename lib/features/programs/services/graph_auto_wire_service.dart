import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/utils/node_result_media.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/utils/graph_auto_wire_live_result.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';

final _log = Logger('GraphAutoWireService');

/// Result of an auto-wire pass over a program graph.
class AutoWireResult {
  final int nodesPatched;
  final int fieldsFilled;
  final List<String> stillEmpty;

  const AutoWireResult({
    required this.nodesPatched,
    required this.fieldsFilled,
    required this.stillEmpty,
  });
}

/// Auto-fills upstream slot templates for all nodes in topological order.
class GraphAutoWireService {
  GraphAutoWireService(this._ref);

  final Ref _ref;

  static const String _autoSlotsKey = GuidedEditorKeys.autoSlotsKey;
  static const String _userClearedKey = GuidedEditorKeys.userClearedKey;

  /// Walks every node and wires empty slot fields from the nearest compatible
  /// upstream producer.
  ///
  /// [persist] false (the pre-run pass) keeps the wiring in memory for this
  /// run only; the editor passes save it.
  AutoWireResult autoWireProgram(
    String programId, {
    Map<String, dynamic>? liveResultsByNodeId,
    bool persist = true,
  }) {
    final graph = _ref.read(simpleGraphProvider(programId));
    final order = graph.topologicalOrder;
    var nodesPatched = 0;
    var fieldsFilled = 0;
    final stillEmpty = <String>[];

    final notifier = _ref.read(simpleGraphProvider(programId).notifier);

    for (var myIndex = 0; myIndex < order.length; myIndex++) {
      final nodeId = order[myIndex];
      final node = graph.byId[nodeId];
      if (node == null || myIndex == 0) {
        continue;
      }

      final slotFields = NodeCapabilityCatalog.slotFieldsFor(node.type);
      if (slotFields.isEmpty) {
        continue;
      }

      final config = Map<String, dynamic>.from(node.config);
      final autoSlots =
          (config[_autoSlotsKey] as List?)?.cast<String>().toSet() ??
          <String>{};
      final userCleared =
          (config[_userClearedKey] as List?)?.cast<String>().toSet() ??
          <String>{};
      final updates = <String, dynamic>{};
      var nodeChanged = false;
      // Show on Glasses shows one thing: what the step right before it made.
      final showOnly = _isDisplayNode(node)
          ? _nearestProducerType(graph, order, myIndex)
          : null;

      for (final field in slotFields) {
        if (userCleared.contains(field)) {
          _log.info(
            '[AUTOWIRE] keep ${node.label}.$field empty (user cleared)',
          );
          continue;
        }

        final expectedDataType = NodeCapabilityCatalog.slotDataTypeForField(
          field,
        );
        if (expectedDataType == null) {
          continue;
        }

        final currentValue = config[field]?.toString() ?? '';
        final isEmpty = currentValue.isEmpty;
        final isAutoFilled = autoSlots.contains(field);
        final isLegacy = _isLegacyTemplate(currentValue, expectedDataType);

        if (showOnly != null &&
            (expectedDataType == GuidedEditorKeys.slotTypeText ||
                expectedDataType == GuidedEditorKeys.slotTypeImage) &&
            expectedDataType != showOnly) {
          // e.g. Camera → Ask Noa → Show on Glasses: show the answer, not the
          // photo from two steps back. A value the user picked is kept.
          if (isAutoFilled && !isEmpty) {
            _log.info(
              '[AUTOWIRE] clear ${node.label}.$field — the step before '
              'makes $showOnly',
            );
            updates[field] = '';
            autoSlots.remove(field);
            nodeChanged = true;
          }
          continue;
        }

        if (!isEmpty && !isAutoFilled && !isLegacy) {
          continue;
        }

        String? matchedTemplate;
        var foundUpstream = false;
        for (var i = myIndex - 1; i >= 0; i--) {
          final candidateNode = graph.byId[order[i]];
          if (candidateNode == null) {
            continue;
          }

          final lookupId = _resolveRegistryId(candidateNode);
          final info = NodeDisplayRegistry.getNodeInfo(lookupId);
          if (info == null || info.outputKeys.isEmpty) {
            continue;
          }

          final candidateSaveAs = candidateNode.config[GuidedEditorKeys.saveAs]
              ?.toString()
              .trim();
          final saveAs = (candidateSaveAs != null && candidateSaveAs.isNotEmpty)
              ? candidateSaveAs
              : null;

          final liveTemplate = _tryLiveJsonTemplate(
            candidateNode: candidateNode,
            info: info,
            expectedDataType: expectedDataType,
            candidateSaveAs: candidateSaveAs,
            liveResultsByNodeId: liveResultsByNodeId,
          );
          if (liveTemplate != null) {
            matchedTemplate = liveTemplate;
            foundUpstream = true;
            break;
          }

          final staticJsonTemplate = GraphAutoWireLiveResult.staticTextTemplate(
            nodeType: candidateNode.type,
            saveAs: saveAs,
          );
          if (staticJsonTemplate != null &&
              expectedDataType == GuidedEditorKeys.slotTypeText) {
            matchedTemplate = staticJsonTemplate;
            foundUpstream = true;
            break;
          }

          String? matchingOutputKey;
          for (final k in info.outputKeys) {
            if (NodeCapabilityCatalog.outputKeyMatchesSlot(
              k,
              expectedDataType,
              candidateNode.type,
            )) {
              matchingOutputKey = k;
              break;
            }
          }

          if (matchingOutputKey != null) {
            matchedTemplate = _slotTemplateForOutputKey(
              outputKey: matchingOutputKey,
              saveAs: saveAs,
              expectedDataType: expectedDataType,
              candidateNode: candidateNode,
            );
            foundUpstream = true;
            break;
          }

          if (saveAs != null &&
              expectedDataType == GuidedEditorKeys.slotTypeText &&
              NodeCapabilityCatalog.outputKeyMatchesSlot(
                saveAs,
                expectedDataType,
                candidateNode.type,
              )) {
            matchedTemplate = '{{$saveAs}}';
            foundUpstream = true;
            break;
          }
        }

        if (matchedTemplate != null && matchedTemplate != currentValue) {
          _log.info(
            '[AUTOWIRE] fill ${node.label}.$field ← $matchedTemplate '
            '(was ${isEmpty ? 'empty' : (isAutoFilled ? 'auto-filled' : 'legacy')} '
            '"$currentValue", userCleared=$userCleared)',
          );
          updates[field] = matchedTemplate;
          autoSlots.add(field);
          fieldsFilled++;
          nodeChanged = true;
        } else if (matchedTemplate == null && isLegacy) {
          final fixed = _fixVibeCodeDotOutputTemplate(
            currentValue: currentValue,
            expectedDataType: expectedDataType,
            graph: graph,
            upstreamIds: order.sublist(0, myIndex),
          );
          if (fixed != null && fixed != currentValue) {
            updates[field] = fixed;
            if (fixed.isEmpty) {
              autoSlots.remove(field);
            } else {
              autoSlots.add(field);
            }
            fieldsFilled++;
            nodeChanged = true;
          }
        } else if (!foundUpstream && isAutoFilled && !isEmpty) {
          updates[field] = '';
          autoSlots.remove(field);
          nodeChanged = true;
        } else if (isEmpty) {
          stillEmpty.add('${node.label}.$field');
        }
      }

      if (nodeChanged) {
        updates[_autoSlotsKey] = autoSlots.toList();
        notifier.updateNode(nodeId, {
          'config': {...config, ...updates},
        }, persist: persist);
        nodesPatched++;
      }
    }

    _log.info(
      'autoWireProgram $programId: patched=$nodesPatched fields=$fieldsFilled',
    );
    return AutoWireResult(
      nodesPatched: nodesPatched,
      fieldsFilled: fieldsFilled,
      stillEmpty: stillEmpty,
    );
  }

  static bool _isDisplayNode(SimpleNode node) {
    return node.type == NodeTypeIds.deviceControl &&
        (node.config[NodeFieldKeys.category] as String? ??
                GuidedEditorKeys.defaultCategory) ==
            GuidedEditorKeys.categoryDisplay;
  }

  /// Text or image — what the nearest earlier step that outputs anything
  /// makes. Null when there is none, or it makes audio (then nothing is
  /// restricted).
  static String? _nearestProducerType(
    SimpleGraph graph,
    List<String> order,
    int myIndex,
  ) {
    for (var i = myIndex - 1; i >= 0; i--) {
      final candidate = graph.byId[order[i]];
      if (candidate == null) {
        continue;
      }
      final info = NodeDisplayRegistry.getNodeInfo(
        _resolveRegistryId(candidate),
      );
      if (info == null || info.outputKeys.isEmpty) {
        continue;
      }
      if (info.outputKeys.any(NodeOutputKeys.isImageKey)) {
        return GuidedEditorKeys.slotTypeImage;
      }
      if (info.outputKeys.any(NodeOutputKeys.isAudioKey)) {
        return null;
      }
      return GuidedEditorKeys.slotTypeText;
    }
    return null;
  }

  static String _slotTemplateForOutputKey({
    required String outputKey,
    required String? saveAs,
    required String expectedDataType,
    required SimpleNode candidateNode,
  }) {
    if (expectedDataType == GuidedEditorKeys.slotTypeText &&
        outputKey == NodeOutputKeys.displayResult) {
      if (saveAs != null && saveAs.isNotEmpty) {
        return '{{$saveAs.text}}';
      }
      return '{{${NodeOutputKeys.displayResult}.text}}';
    }

    final displayTextPath = candidateNode.config[GuidedEditorKeys.textInputPath]
        ?.toString()
        .trim();
    if (expectedDataType == GuidedEditorKeys.slotTypeText &&
        displayTextPath != null &&
        displayTextPath.isNotEmpty &&
        candidateNode.type == NodeTypeIds.deviceControl &&
        candidateNode.config[GuidedEditorKeys.category]?.toString() ==
            GuidedEditorKeys.categoryDisplay) {
      return displayTextPath;
    }

    return NodeResultMedia.binarySlotTemplate(
      outputKey: outputKey,
      saveAs: saveAs,
    );
  }

  static String? _tryLiveJsonTemplate({
    required SimpleNode candidateNode,
    required NodeDisplayInfo info,
    required String expectedDataType,
    required String? candidateSaveAs,
    required Map<String, dynamic>? liveResultsByNodeId,
  }) {
    if (liveResultsByNodeId == null) {
      return null;
    }
    if (!GraphAutoWireLiveResult.complexJsonNodeTypes.contains(
          candidateNode.type,
        ) ||
        expectedDataType != GuidedEditorKeys.slotTypeText) {
      return null;
    }

    final saveAsKey = (candidateSaveAs != null && candidateSaveAs.isNotEmpty)
        ? candidateSaveAs
        : info.primaryOutputKey.isNotEmpty
        ? info.primaryOutputKey
        : (info.outputKeys.firstOrNull ?? '');
    if (saveAsKey.isEmpty) {
      return null;
    }

    final liveResult = liveResultsByNodeId[candidateNode.id];
    if (liveResult == null) {
      return null;
    }

    final leafPath = GraphAutoWireLiveResult.bestTextLeaf(liveResult);
    if (leafPath == null) {
      return null;
    }
    return '{{$saveAsKey.$leafPath}}';
  }

  static bool _isLegacyTemplate(String currentValue, String expectedDataType) {
    if (currentValue.isEmpty) {
      return false;
    }
    final inner = RegExp(r'^\{\{(.+)\}\}$')
        .firstMatch(currentValue.trim())
        ?.group(1);
    if (inner == null) {
      return false;
    }
    if (inner.endsWith('.output')) {
      return true;
    }
    final firstSegment = inner.split('.').first;
    if (firstSegment.contains(' ')) {
      return true;
    }
    if (expectedDataType == GuidedEditorKeys.slotTypeText) {
      return NodeOutputKeys.isBinary(firstSegment);
    }
    return false;
  }

  /// Rewrites VibeCode `{{Node Label.output}}` to a real output key, or clears
  /// image slots when upstream only produces text (e.g. noaAi → noa_result).
  static String? _fixVibeCodeDotOutputTemplate({
    required String currentValue,
    required String expectedDataType,
    required SimpleGraph graph,
    required List<String> upstreamIds,
  }) {
    final inner = RegExp(r'^\{\{(.+)\}\}$')
        .firstMatch(currentValue.trim())
        ?.group(1);
    if (inner == null || !inner.endsWith('.output')) {
      return null;
    }
    final prefix = inner.substring(0, inner.length - '.output'.length).trim();
    if (prefix.isEmpty) {
      return null;
    }

    for (final uid in upstreamIds.reversed) {
      final upstream = graph.byId[uid];
      if (upstream == null) {
        continue;
      }
      final label = upstream.label.trim();
      final saveAs =
          upstream.config[GuidedEditorKeys.saveAs]?.toString().trim() ?? '';
      final prefixMatch =
          (label.isNotEmpty && label == prefix) ||
          (saveAs.isNotEmpty && saveAs == prefix);
      if (!prefixMatch) {
        continue;
      }

      final info = NodeDisplayRegistry.getNodeInfo(
        _resolveRegistryId(upstream),
      );
      if (info == null || info.outputKeys.isEmpty) {
        return '';
      }

      if (expectedDataType == GuidedEditorKeys.slotTypeImage) {
        String? imageKey;
        for (final k in info.outputKeys) {
          if (k.contains('image') || k == NodeOutputKeys.editedImage) {
            imageKey = k;
            break;
          }
        }
        if (imageKey == null) {
          return '';
        }
        if (saveAs.isNotEmpty && saveAs == prefix) {
          return '{{$saveAs.$imageKey}}';
        }
        return '{{$label.$imageKey}}';
      }

      final key = info.primaryOutputKey.isNotEmpty
          ? info.primaryOutputKey
          : info.outputKeys.first;
      if (saveAs.isNotEmpty && saveAs == key) {
        return '{{$saveAs}}';
      }
      if (label.isNotEmpty && label == prefix) {
        return '{{$label.$key}}';
      }
      return '{{$prefix.$key}}';
    }
    return null;
  }

  static String _resolveRegistryId(SimpleNode node) {
    if (node.type != NodeTypeIds.deviceControl) {
      return node.type;
    }
    return switch (node.config[NodeFieldKeys.category] as String? ??
        GuidedEditorKeys.defaultCategory) {
      GuidedEditorKeys.categoryCamera => GuidedEditorKeys.categoryCamera,
      GuidedEditorKeys.categoryMicrophone =>
        GuidedEditorKeys.categoryMicrophone,
      GuidedEditorKeys.categoryImu => GuidedEditorKeys.categoryImu,
      _ => 'deviceControl',
    };
  }
}

final graphAutoWireServiceProvider = Provider<GraphAutoWireService>((ref) {
  return GraphAutoWireService(ref);
});
