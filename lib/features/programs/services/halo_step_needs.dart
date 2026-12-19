import 'package:noa/core/constants/legacy_node_type_ids.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

/// Which steps can only run with a Halo connected.
///
/// Take Photo and Motion Sensor read Halo hardware. Record Audio and Show on
/// Glasses use Halo when it is connected and the phone when it is not, so an
/// app made only of those still runs without glasses.
abstract final class HaloStepNeeds {
  HaloStepNeeds._();

  static const Set<String> _haloOnlyCategories = {
    GuidedEditorKeys.categoryCamera,
    GuidedEditorKeys.categoryImu,
  };

  /// True when [node] cannot run without a Halo.
  static bool needsHalo(SimpleNode node) {
    if (node.type == LegacyNodeTypeIds.camera ||
        node.type == LegacyNodeTypeIds.imu) {
      return true;
    }
    if (node.type != NodeTypeIds.deviceControl) {
      return false;
    }
    final category = node.config[GuidedEditorKeys.category]?.toString();
    return _haloOnlyCategories.contains(category);
  }

  /// The first step in [nodes] that needs a Halo, or null.
  static SimpleNode? firstHaloOnlyStep(Iterable<SimpleNode> nodes) {
    for (final node in nodes) {
      if (!node.isSuggestion && needsHalo(node)) {
        return node;
      }
    }
    return null;
  }

  /// "Take Photo needs your Halo. Connect it to run this app."
  static String connectMessage(SimpleNode step) {
    final name =
        NodeDisplayRegistry.getNodeInfoForStep(
          step.type,
          step.config,
        )?.displayName ??
        'This app';
    return '$name needs your Halo. Connect it to run this app.';
  }
}
