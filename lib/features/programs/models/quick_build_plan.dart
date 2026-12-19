import 'package:noa/core/constants/node_field_keys.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';

/// What starts a Quick-built mini app.
enum QuickBuildInput { haloPhoto, voice, phonePhoto, words }

/// Where a Quick-built mini app sends Noa's answer.
enum QuickBuildOutput { halo, speak }

/// One step to add to the editor: a node palette id plus config that
/// overrides the palette's starter config.
class QuickBuildStep {
  const QuickBuildStep(this.paletteType, [this.config = const {}]);

  final String paletteType;
  final Map<String, dynamic> config;
}

/// The three Quick answers, turned into editor steps in run order:
/// input (if any), one Noa AI step with the task as its prompt, then outputs.
/// Auto-wire connects them once they are in the graph.
class QuickBuildPlan {
  const QuickBuildPlan({
    required this.input,
    required this.task,
    required this.outputs,
  });

  final QuickBuildInput input;
  final String task;
  final Set<QuickBuildOutput> outputs;

  List<QuickBuildStep> get steps {
    final inputPalette = switch (input) {
      QuickBuildInput.haloPhoto => GuidedEditorKeys.categoryCamera,
      QuickBuildInput.voice => GuidedEditorKeys.categoryMicrophone,
      QuickBuildInput.phonePhoto => NodeTypeIds.pickFile,
      QuickBuildInput.words => null,
    };
    return [
      if (inputPalette != null) QuickBuildStep(inputPalette),
      QuickBuildStep(NodeTypeIds.noaAi, {NodeFieldKeys.prompt: task.trim()}),
      // Fixed order so the screen shows the answer before it is spoken.
      if (outputs.contains(QuickBuildOutput.halo))
        const QuickBuildStep(NodeTypeIds.deviceControl),
      if (outputs.contains(QuickBuildOutput.speak))
        const QuickBuildStep(NodeTypeIds.tts),
    ];
  }
}
