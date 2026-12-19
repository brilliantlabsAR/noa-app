import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/guided/guided_node_card.dart';
import 'package:noa/features/programs/guided/widgets/guided_flow_view.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

final _nodes = [
  const SimpleNode(
    id: 'cam',
    type: NodeTypeIds.deviceControl,
    label: 'cam',
    config: {'category': 'camera'},
  ),
  const SimpleNode(
    id: 'ai',
    type: NodeTypeIds.noaAi,
    label: 'ai',
    config: {
      'saveAs': 'noaResult',
      'prompt': 'Read the sign',
      'imageInputPath': '{{imageBytes}}',
    },
  ),
  const SimpleNode(
    id: 'speak',
    type: NodeTypeIds.tts,
    label: 'speak',
    config: {'textInputPath': '{{noaResult.text}}'},
  ),
];

Future<void> _pump(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: GuidedFlowView(
          nodes: _nodes,
          stateOf: (_) => GuidedNodeState.valid,
          onStepTap: (_) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(320, 640), Size(1024, 1366)]) {
    testWidgets('shows what each step uses at ${size.width.toInt()} wide', (
      tester,
    ) async {
      await _pump(tester, size);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Starts the app'), findsOneWidget);
      expect(find.textContaining('Photo from'), findsOneWidget);
      expect(find.textContaining('Text from'), findsOneWidget);
    });
  }

  testWidgets('tapping a row opens that step', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SimpleNode? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GuidedFlowView(
            nodes: _nodes,
            stateOf: (_) => GuidedNodeState.valid,
            onStepTap: (n) => tapped = n,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Text from'));
    expect(tapped?.id, 'speak');
  });
}
