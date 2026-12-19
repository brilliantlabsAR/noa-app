import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/services/step_flow_links.dart';
import 'package:noa/features/programs/simple/simple_graph.dart';

SimpleNode _node(String id, String type, Map<String, dynamic> config) =>
    SimpleNode(id: id, type: type, label: id, config: config);

void main() {
  test('nearest earlier step with the same name wins', () {
    final nodes = [
      _node('a', NodeTypeIds.noaAi, {'prompt': 'one'}),
      _node('b', NodeTypeIds.noaAi, {'prompt': 'two'}),
      _node('c', NodeTypeIds.tts, {'textInputPath': '{{noaResult.text}}'}),
    ];
    expect(StepFlowLinks.build(nodes)['c'], const [
      StepFlowLink(fromId: 'b', toId: 'c', kind: StepDataKind.text),
    ]);
  });

  test('finds templates inside a nested request body, once per source', () {
    final nodes = [
      _node('a', NodeTypeIds.noaAi, {'saveAs': 'answer'}),
      _node('b', NodeTypeIds.httpApi, {
        'url': 'https://example.com/{{answer.text}}',
        'body': {
          'q': '{{answer.text}}',
          'list': ['{{answer.extra}}'],
        },
      }),
    ];
    expect(StepFlowLinks.build(nodes)['b'], const [
      StepFlowLink(fromId: 'a', toId: 'b', kind: StepDataKind.text),
    ]);
  });

  test('a later step or an unknown name is not a link', () {
    final nodes = [
      _node('a', NodeTypeIds.tts, {'textInputPath': '{{noaResult.text}}'}),
      _node('b', NodeTypeIds.noaAi, {'prompt': '{{nobody.text}}'}),
    ];
    final links = StepFlowLinks.build(nodes);
    expect(links['a'], isEmpty);
    expect(links['b'], isEmpty);
  });
}
