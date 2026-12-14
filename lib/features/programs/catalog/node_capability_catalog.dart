import 'package:noa/core/constants/node_config_classes.dart';
import 'package:noa/core/constants/node_enums.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/program_config_constants.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// Unified node metadata for validation, auto-wire, and slot pickers.
abstract final class NodeCapabilityCatalog {
  NodeCapabilityCatalog._();

  static const Set<String> _slotFieldNamePatterns = {
    GuidedEditorKeys.textInputPath,
    GuidedEditorKeys.imageInputPath,
    GuidedEditorKeys.audioInputPath,
    GuidedEditorKeys.audioKey,
    GuidedEditorKeys.inputPath,
    'prompt',
  };

  static String canonicalType(String nodeType, [Map<String, dynamic>? config]) {
    final cfg = config != null
        ? Map<String, dynamic>.from(config)
        : <String, dynamic>{};
    return ProgramConstants.normalizeType(nodeType, cfg);
  }

  static bool isRegistered(String nodeType) {
    return NodeConfigRegistry.isSupported(canonicalType(nodeType));
  }

  /// Slot fields that accept upstream `{{…}}` templates for [nodeType].
  static List<String> slotFieldsFor(String nodeType) {
    final canonical = canonicalType(nodeType);
    // Pick File reads nothing upstream; its `prompt` is the picker label.
    if (canonical == NodeTypeIds.pickFile) {
      return [];
    }
    final config = NodeConfigRegistry.getConfig(canonical);
    if (config == null) {
      return [];
    }
    final fields = <String>{};
    for (final name in config.allFields) {
      if (_slotFieldNamePatterns.contains(name) ||
          name.endsWith('InputPath') ||
          name == 'inputPath' ||
          name == 'audioKey') {
        fields.add(name);
      }
    }
    for (final name in GuidedEditorKeys.slotFieldTypes.keys) {
      if (config.allFields.contains(name)) {
        fields.add(name);
      }
    }
    return fields.toList();
  }

  /// Data keys this node exposes to downstream templates (flat keys).
  static Set<String> outputKeysFor(SimpleNode node) {
    final canonical = canonicalType(node.type);
    final info =
        NodeDisplayRegistry.getNodeInfo(canonical) ??
        NodeDisplayRegistry.getNodeInfo(node.type);

    if (canonical == 'deviceControl') {
      final category =
          node.config[GuidedEditorKeys.category]?.toString() ??
          GuidedEditorKeys.defaultCategory;
      return switch (category) {
        GuidedEditorKeys.categoryCamera => {NodeOutputKeys.imageBytes},
        GuidedEditorKeys.categoryMicrophone => {NodeOutputKeys.audioBytes},
        GuidedEditorKeys.categoryImu => {NodeOutputKeys.imuData},
        GuidedEditorKeys.categoryDisplay => {NodeOutputKeys.displayResult},
        _ => {NodeOutputKeys.displayResult},
      };
    }

    // Only the kind it picks, so wiring never feeds text into an image slot.
    if (canonical == NodeTypeIds.pickFile) {
      final isText =
          node.config['fileKind']?.toString() == PickFileKind.text.value;
      return {
        if (isText) NodeOutputKeys.fileText else NodeOutputKeys.imageBytes,
        NodeOutputKeys.fileName,
      };
    }

    if (info != null && info.outputKeys.isNotEmpty) {
      return Set<String>.from(info.outputKeys);
    }

    return switch (canonical) {
      'camera' || 'microphone' => {
        if (canonical == 'camera')
          NodeOutputKeys.imageBytes
        else
          NodeOutputKeys.audioBytes,
      },
      _ => const <String>{},
    };
  }

  /// All template keys downstream nodes may reference from [node] (flat + dotted).
  static Set<String> availableTemplateKeysFor(SimpleNode node) {
    final keys = <String>{...outputKeysFor(node)};
    final saveAs = node.config[GuidedEditorKeys.saveAs]?.toString().trim();
    if (saveAs != null && saveAs.isNotEmpty) {
      keys.add(saveAs);
      for (final out in outputKeysFor(node)) {
        keys.add('$saveAs.$out');
      }
    }
    final label = node.label.trim();
    if (label.isNotEmpty) {
      for (final out in outputKeysFor(node)) {
        keys.add('$label.$out');
      }
    }
    return keys;
  }

  /// Slot data type for auto-wire compatibility (`text`, `image`, `audio`, `any`).
  static String? slotDataTypeForField(String field) {
    return GuidedEditorKeys.slotFieldTypes[field] ??
        (field == 'prompt' ? GuidedEditorKeys.slotTypeText : null);
  }

  static bool outputKeyMatchesSlot(
    String outputKey,
    String slotDataType,
    String candidateNodeType,
  ) {
    if (slotDataType == GuidedEditorKeys.slotTypeText) {
      const complexJsonTypes = {'httpApi', 'n8n', 'openclaw', 'webhookTrigger'};
      if (complexJsonTypes.contains(canonicalType(candidateNodeType))) {
        return false;
      }
      return !NodeOutputKeys.isBinary(outputKey) &&
          !NodeOutputKeys.isImageKey(outputKey) &&
          !NodeOutputKeys.isAudioKey(outputKey);
    }
    // A transcript is text, not audio.
    return switch (slotDataType) {
      GuidedEditorKeys.slotTypeImage => NodeOutputKeys.isImageKey(outputKey),
      GuidedEditorKeys.slotTypeAudio => NodeOutputKeys.isAudioKey(outputKey),
      _ => true,
    };
  }

  /// Topological index upstream ∪ edge upstream.
  static Set<String> upstreamNodeIds(String nodeId, SimpleGraph graph) {
    final order = graph.topologicalOrder;
    final indexUpstream = <String>{};
    final idx = order.indexOf(nodeId);
    if (idx > 0) {
      indexUpstream.addAll(order.sublist(0, idx));
    }

    final edgeUpstream = <String>{};
    final queue = <String>[nodeId];
    while (queue.isNotEmpty) {
      final current = queue.removeLast();
      for (final edge in graph.edges.where((e) => e.to == current)) {
        if (edgeUpstream.add(edge.from)) {
          queue.add(edge.from);
        }
      }
    }
    return {...indexUpstream, ...edgeUpstream};
  }

  /// Whether `{{expr}}` can be satisfied by upstream nodes (mirrors runtime resolver).
  static bool templateExpressionSatisfied(
    String expr,
    SimpleGraph graph,
    Set<String> upstreamIds,
  ) {
    final flatKeys = <String>{};
    for (final uid in upstreamIds) {
      final upstream = graph.byId[uid];
      if (upstream != null) {
        flatKeys.addAll(availableTemplateKeysFor(upstream));
      }
    }

    if (flatKeys.contains(expr)) {
      return true;
    }

    final parts = expr.split('.');
    if (parts.length < 2) {
      return false;
    }

    final prefix = parts.first.toLowerCase();
    final leafPath = parts.sublist(1);
    final leafKey = leafPath.last;

    for (final uid in upstreamIds) {
      final upstream = graph.byId[uid];
      if (upstream == null) {
        continue;
      }
      final saveAs =
          upstream.config[GuidedEditorKeys.saveAs]?.toString().trim() ?? '';
      final labelPrefix = upstream.label.trim().toLowerCase();
      final prefixMatch =
          (saveAs.isNotEmpty && saveAs.toLowerCase() == prefix) ||
          (labelPrefix.isNotEmpty && labelPrefix.startsWith(prefix)) ||
          upstream.id.toLowerCase().startsWith(prefix);

      if (!prefixMatch) {
        continue;
      }

      final outputs = outputKeysFor(upstream);
      if (outputs.contains(leafKey) ||
          outputs.contains(leafPath.join('.')) ||
          expr.endsWith('.${NodeOutputKeys.audioBytes}') &&
              outputs.contains(NodeOutputKeys.audioBytes) ||
          expr.endsWith('.${NodeOutputKeys.imageBytes}') &&
              outputs.contains(NodeOutputKeys.imageBytes)) {
        return true;
      }
      if (saveAs.isNotEmpty && saveAs.toLowerCase() == prefix) {
        return true;
      }
    }
    return false;
  }
}
