import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/constants/guided_editor_keys.dart';
import 'package:noa/features/programs/models/quick_build_plan.dart';
import 'package:noa/features/programs/providers/quick_build_plans_provider.dart';
import 'package:noa/features/programs/services/graph_auto_wire_service.dart';
import 'package:noa/features/programs/services/step_flow_links.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';
import 'package:noa/features/programs/simple/simple_graph_provider.dart';

/// Starts empty, appends nodes in a chain, and applies `updateNode` locally
/// (no server sync).
class _FakeGraph extends SimpleGraphNotifier {
  @override
  SimpleGraph build(String programId) => const SimpleGraph();

  void append(SimpleNode node) {
    final last = state.nodes.isEmpty ? null : state.nodes.last;
    state = state.copyWith(
      nodes: [...state.nodes, node],
      edges: [
        ...state.edges,
        if (last != null) SimpleEdge(from: last.id, to: node.id),
      ],
    );
  }

  @override
  void updateNode(
    String nodeId,
    Map<String, dynamic> patch, {
    bool persist = true,
  }) {
    final config = Map<String, dynamic>.from(patch['config'] as Map);
    state = state.copyWith(
      nodes: [
        for (final n in state.nodes)
          n.id == nodeId ? n.copyWith(config: config) : n,
      ],
    );
  }
}

/// The node the editor makes for a Quick step: the palette's starter config
/// (as in the editor's palette resolve) plus the step's own config.
SimpleNode _nodeFor(QuickBuildStep step, int index) {
  final (type, starter) = switch (step.paletteType) {
    GuidedEditorKeys.categoryCamera => (
      NodeTypeIds.deviceControl,
      {'category': 'camera', 'cameraAction': 'capture'},
    ),
    GuidedEditorKeys.categoryMicrophone => (
      NodeTypeIds.deviceControl,
      {
        'category': 'microphone',
        'audioAction': 'record',
        'returnAudioBytes': true,
      },
    ),
    NodeTypeIds.deviceControl => (
      NodeTypeIds.deviceControl,
      {'category': 'display', 'displayAction': 'showText'},
    ),
    NodeTypeIds.pickFile => (NodeTypeIds.pickFile, {'fileKind': 'image'}),
    NodeTypeIds.noaAi => (NodeTypeIds.noaAi, {'saveAs': 'noaResult'}),
    final other => (other, <String, dynamic>{}),
  };
  return SimpleNode(
    id: 'n$index',
    type: type,
    label: 'n$index',
    config: {...starter, ...step.config},
    position: Offset(0, index * 100.0),
  );
}

/// Adds the plan's steps one by one with an auto-wire pass after each, as
/// the editor does, and returns the wired nodes in order.
List<SimpleNode> _wire(QuickBuildPlan plan) {
  final container = ProviderContainer(
    overrides: [simpleGraphNotifierProvider('p').overrideWith(_FakeGraph.new)],
  );
  addTearDown(container.dispose);
  final graph =
      container.read(simpleGraphNotifierProvider('p').notifier) as _FakeGraph;
  final steps = plan.steps;
  for (var i = 0; i < steps.length; i++) {
    graph.append(_nodeFor(steps[i], i));
    container.read(graphAutoWireServiceProvider).autoWireProgram('p');
  }
  return container.read(simpleGraphProvider('p')).nodes;
}

String _slot(SimpleNode node, String field) =>
    node.config[field]?.toString() ?? '';

void main() {
  group('steps', () {
    test('photo in, Halo and speech out', () {
      const plan = QuickBuildPlan(
        input: QuickBuildInput.haloPhoto,
        task: '  Read the sign  ',
        outputs: {QuickBuildOutput.speak, QuickBuildOutput.halo},
      );
      final steps = plan.steps;
      expect(steps.map((s) => s.paletteType).toList(), [
        GuidedEditorKeys.categoryCamera,
        NodeTypeIds.noaAi,
        NodeTypeIds.deviceControl,
        NodeTypeIds.tts,
      ]);
      expect(steps[1].config['prompt'], 'Read the sign');
    });

    test('words only has no input step', () {
      const plan = QuickBuildPlan(
        input: QuickBuildInput.words,
        task: 'A fun fact',
        outputs: {QuickBuildOutput.speak},
      );
      expect(plan.steps.map((s) => s.paletteType).toList(), [
        NodeTypeIds.noaAi,
        NodeTypeIds.tts,
      ]);
    });
  });

  group('auto-wire links every Quick plan', () {
    const allOutputs = {QuickBuildOutput.halo, QuickBuildOutput.speak};

    test('Halo photo feeds Noa, Noa feeds the screen and speech', () {
      final nodes = _wire(
        const QuickBuildPlan(
          input: QuickBuildInput.haloPhoto,
          task: 'What is this?',
          outputs: allOutputs,
        ),
      );
      expect(_slot(nodes[1], 'imageInputPath'), isNotEmpty);
      expect(_slot(nodes[2], 'textInputPath'), contains('noaResult'));
      // Show on Halo returns the text it showed, so speech says the answer.
      expect(_slot(nodes[3], 'textInputPath'), '{{displayResult.text}}');
    });

    test('voice feeds Noa as audio', () {
      final nodes = _wire(
        const QuickBuildPlan(
          input: QuickBuildInput.voice,
          task: 'Answer me',
          outputs: {QuickBuildOutput.speak},
        ),
      );
      expect(_slot(nodes[1], 'audioInputPath'), isNotEmpty);
      expect(_slot(nodes[1], 'imageInputPath'), isEmpty);
      expect(_slot(nodes[2], 'textInputPath'), contains('noaResult'));
    });

    test('a phone photo feeds Noa as an image', () {
      final nodes = _wire(
        const QuickBuildPlan(
          input: QuickBuildInput.phonePhoto,
          task: 'Describe it',
          outputs: {QuickBuildOutput.halo},
        ),
      );
      expect(_slot(nodes[1], 'imageInputPath'), isNotEmpty);
      expect(_slot(nodes[2], 'textInputPath'), contains('noaResult'));
    });
  });

  group('Flow view reads the wired steps', () {
    test('Halo photo app links every step to the one before', () {
      final nodes = _wire(
        const QuickBuildPlan(
          input: QuickBuildInput.haloPhoto,
          task: 'What is this?',
          outputs: {QuickBuildOutput.halo, QuickBuildOutput.speak},
        ),
      );
      final links = StepFlowLinks.build(nodes);
      expect(links['n0'], isEmpty);
      expect(links['n1'], const [
        StepFlowLink(fromId: 'n0', toId: 'n1', kind: StepDataKind.image),
      ]);
      expect(links['n2'], const [
        StepFlowLink(fromId: 'n1', toId: 'n2', kind: StepDataKind.text),
      ]);
      expect(links['n3'], const [
        StepFlowLink(fromId: 'n2', toId: 'n3', kind: StepDataKind.text),
      ]);
    });

    test('voice app shows sound going into Noa', () {
      final nodes = _wire(
        const QuickBuildPlan(
          input: QuickBuildInput.voice,
          task: 'Answer me',
          outputs: {QuickBuildOutput.speak},
        ),
      );
      expect(StepFlowLinks.build(nodes)['n1'], const [
        StepFlowLink(fromId: 'n0', toId: 'n1', kind: StepDataKind.audio),
      ]);
    });
  });

  group('plan store', () {
    test('take returns the plan once', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      const plan = QuickBuildPlan(
        input: QuickBuildInput.words,
        task: 'Hi',
        outputs: {QuickBuildOutput.halo},
      );
      final plans = container.read(quickBuildPlansProvider.notifier);
      plans.put('a', plan);
      expect(plans.take('a'), same(plan));
      expect(plans.take('a'), isNull);
    });
  });
}
