import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/simple/components/node_models.dart';

void main() {
  test('guided palette offers webhook trigger', () {
    final webhook = NodeDisplayRegistry.getNodeInfo(NodeTypeIds.webhookTrigger);
    expect(webhook, isNotNull);
    expect(NodeDisplayRegistry.isGuidedPaletteOffered(webhook!), isTrue);

    final noa = NodeDisplayRegistry.getNodeInfo(NodeTypeIds.noaAi);
    expect(noa, isNotNull);
    expect(NodeDisplayRegistry.isGuidedPaletteOffered(noa!), isTrue);
  });
}
