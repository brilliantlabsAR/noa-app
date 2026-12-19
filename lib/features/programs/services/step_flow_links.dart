import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/catalog/node_capability_catalog.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/constants/node_save_as_defaults.dart';
import 'package:noa/features/programs/simple/constants/node_output_keys.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// What kind of data one step hands to another.
enum StepDataKind { text, image, audio }

/// One step using an earlier step's result.
class StepFlowLink {
  const StepFlowLink({
    required this.fromId,
    required this.toId,
    required this.kind,
  });

  final String fromId;
  final String toId;
  final StepDataKind kind;

  @override
  bool operator ==(Object other) =>
      other is StepFlowLink &&
      other.fromId == fromId &&
      other.toId == toId &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(fromId, toId, kind);
}

/// Works out which earlier step each step reads from.
///
/// Steps run in list order; a step "uses" another when one of its config
/// values holds a `{{name...}}` template whose first part is that step's
/// Save As name, one of its output keys or its label. The nearest earlier
/// step wins, matching how the runtime resolves duplicate names.
abstract final class StepFlowLinks {
  StepFlowLinks._();

  static final RegExp _template = RegExp(r'\{\{([^}]+)\}\}');

  /// Links for every step in [ordered], keyed by the using step's id.
  /// Every id in [ordered] has an entry, empty when it uses nothing.
  static Map<String, List<StepFlowLink>> build(List<SimpleNode> ordered) {
    final result = <String, List<StepFlowLink>>{};
    for (var i = 0; i < ordered.length; i++) {
      result[ordered[i].id] = forStep(ordered[i], ordered.sublist(0, i));
    }
    return result;
  }

  /// Links into [node] from the steps that run before it ([upstream], in
  /// run order).
  static List<StepFlowLink> forStep(
    SimpleNode node,
    List<SimpleNode> upstream,
  ) {
    final links = <StepFlowLink>[];
    node.config.forEach((field, value) {
      for (final expr in _expressions(value)) {
        final root = expr.split('.').first.trim();
        if (root.isEmpty) {
          continue;
        }
        final source = _sourceFor(root, upstream);
        if (source == null) {
          continue;
        }
        final link = StepFlowLink(
          fromId: source.id,
          toId: node.id,
          kind: _kindFor(field, root),
        );
        if (!links.contains(link)) {
          links.add(link);
        }
      }
    });
    return links;
  }

  static Iterable<String> _expressions(Object? value) sync* {
    if (value is String) {
      for (final m in _template.allMatches(value)) {
        yield m.group(1)!;
      }
    } else if (value is Map) {
      for (final v in value.values) {
        yield* _expressions(v);
      }
    } else if (value is List) {
      for (final v in value) {
        yield* _expressions(v);
      }
    }
  }

  static SimpleNode? _sourceFor(String root, List<SimpleNode> upstream) {
    for (final candidate in upstream.reversed) {
      if (_namesFor(candidate).contains(root)) {
        return candidate;
      }
    }
    return null;
  }

  static Set<String> _namesFor(SimpleNode node) {
    final saveAs = node.config[GuidedEditorKeys.saveAs]?.toString().trim();
    final fallback = _defaultSaveAs(node.type);
    final label = node.label.trim();
    return {
      if (saveAs != null && saveAs.isNotEmpty) saveAs,
      ?fallback,
      if (label.isNotEmpty) label,
      ...NodeCapabilityCatalog.outputKeysFor(node),
    };
  }

  /// Context name used by steps saved before Save As was always written.
  static String? _defaultSaveAs(String nodeType) {
    return switch (nodeType) {
      NodeTypeIds.httpApi || NodeTypeIds.n8n => NodeSaveAsDefaults.apiResponse,
      NodeTypeIds.openclaw => NodeSaveAsDefaults.openclawResult,
      NodeTypeIds.noaAi => NodeSaveAsDefaults.noaResult,
      NodeTypeIds.webhookTrigger => NodeSaveAsDefaults.webhookPayload,
      _ => null,
    };
  }

  static StepDataKind _kindFor(String field, String root) {
    switch (GuidedEditorKeys.slotFieldTypes[field]) {
      case GuidedEditorKeys.slotTypeImage:
        return StepDataKind.image;
      case GuidedEditorKeys.slotTypeAudio:
        return StepDataKind.audio;
      case GuidedEditorKeys.slotTypeText:
        return StepDataKind.text;
    }
    if (NodeOutputKeys.isImageKey(root)) {
      return StepDataKind.image;
    }
    if (NodeOutputKeys.isAudioKey(root)) {
      return StepDataKind.audio;
    }
    return StepDataKind.text;
  }
}
