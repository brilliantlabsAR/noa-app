import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/guided/widgets/step_uses_lines.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

const _nodes = [
  SimpleNode(
    id: 'cam',
    type: NodeTypeIds.deviceControl,
    label: 'cam',
    config: {'category': 'camera'},
  ),
  SimpleNode(
    id: 'ai',
    type: NodeTypeIds.noaAi,
    label: 'ai',
    config: {
      'saveAs': 'noaResult',
      'prompt': 'Read the sign',
      'imageInputPath': '{{imageBytes}}',
    },
  ),
  SimpleNode(
    id: 'speak',
    type: NodeTypeIds.tts,
    label: 'speak',
    config: {'textInputPath': '{{noaResult.text}}'},
  ),
];

Future<void> _pump(
  WidgetTester tester,
  Size size,
  List<SimpleNode> nodes, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final uses = StepUse.forSteps(nodes);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
        child: Scaffold(
          body: ListView(
            // Room the drag handle takes beside each card in the editor.
            padding: const EdgeInsets.only(left: 72, right: 16),
            children: [
              for (final node in nodes)
                GuidedNodeCard(
                  node: node,
                  uses: uses[node.id]!,
                  nodeState: GuidedNodeState.valid,
                  isDirty: false,
                  onTap: () {},
                  onLongPress: () {},
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final (size, scale) in const [
    (Size(320, 640), 1.0),
    (Size(320, 1200), 2.0),
    (Size(1024, 1366), 1.0),
  ]) {
    testWidgets('cards show what each step uses at ${size.width.toInt()} wide, '
        'text x$scale', (tester) async {
      await _pump(tester, size, _nodes, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.text('Photo from step 1'), findsOneWidget);
      expect(find.text('Text from step 2'), findsOneWidget);
      // The first step uses nothing, so it has no line.
      expect(find.byType(StepUsesLines), findsNWidgets(2));
    });
  }

  test('numbers follow the new order after a reorder', () {
    final uses = StepUse.forSteps([
      const SimpleNode(
        id: 'first',
        type: NodeTypeIds.pickFile,
        label: 'first',
        config: {},
      ),
      ..._nodes,
    ]);
    expect(uses['speak']!.single.fromStep, 3);
  });
}
