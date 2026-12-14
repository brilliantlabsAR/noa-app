import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/removed_program_node_types.dart';

void main() {
  group('RemovedProgramNodeTypes', () {
    test('matches canonical and legacy flow-control ids', () {
      expect(RemovedProgramNodeTypes.matches('waitFor'), isTrue);
      expect(RemovedProgramNodeTypes.matches('wait_for'), isTrue);
      expect(RemovedProgramNodeTypes.matches('loop'), isTrue);
      expect(RemovedProgramNodeTypes.matches('trigger'), isTrue);
      expect(RemovedProgramNodeTypes.matches('deviceEvent'), isTrue);
      expect(RemovedProgramNodeTypes.matches('deviceControl'), isFalse);
      expect(RemovedProgramNodeTypes.matches('noaAi'), isFalse);
      expect(RemovedProgramNodeTypes.matches('narrativeAi'), isTrue);
      expect(RemovedProgramNodeTypes.matches('narrative_ai'), isTrue);
    });
  });
}
