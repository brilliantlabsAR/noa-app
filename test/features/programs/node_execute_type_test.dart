import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/features/programs/utils/node_execute_type.dart';

void main() {
  group('NodeExecuteType.catalog', () {
    test('folds legacy AI types into primary cloud nodes', () {
      expect(NodeExecuteType.catalog('aiText'), NodeTypeIds.noaAi);
      expect(NodeExecuteType.catalog('aiTranslate'), NodeTypeIds.noaAi);
      expect(NodeExecuteType.catalog('aiTool'), NodeTypeIds.noaAi);
      expect(NodeExecuteType.catalog('aiHandleMultimodal'), NodeTypeIds.noaAi);
      expect(NodeExecuteType.catalog('aiImage'), NodeTypeIds.aiImageEdit);
      expect(NodeExecuteType.catalog('noa_ai'), NodeTypeIds.noaAi);
    });

    test('passes through primary cloud and speech types', () {
      expect(NodeExecuteType.catalog('noaAi'), NodeTypeIds.noaAi);
      expect(NodeExecuteType.catalog('aiImageEdit'), NodeTypeIds.aiImageEdit);
      expect(NodeExecuteType.catalog('transcribe'), NodeTypeIds.stt);
      expect(NodeExecuteType.catalog('caption'), NodeTypeIds.caption);
    });
  });

  group('NodeExecuteType output helpers', () {
    test('producesTextOutput for text and speech nodes', () {
      expect(NodeExecuteType.producesTextOutput('noaAi'), isTrue);
      expect(NodeExecuteType.producesTextOutput('aiImageEdit'), isFalse);
      expect(NodeExecuteType.producesTextOutput('aiImage'), isFalse);
      expect(NodeExecuteType.producesTextOutput('aiText'), isTrue);
      expect(NodeExecuteType.producesTextOutput('stt'), isTrue);
      expect(NodeExecuteType.producesTextOutput('caption'), isTrue);
    });

    test('producesImageOutput for image edit only', () {
      expect(NodeExecuteType.producesImageOutput('aiImageEdit'), isTrue);
      expect(NodeExecuteType.producesImageOutput('aiImage'), isTrue);
      expect(NodeExecuteType.producesImageOutput('noaAi'), isFalse);
      expect(NodeExecuteType.producesImageOutput('caption'), isFalse);
    });

    test('producesJsonTextOutput for HTTP and webhook nodes', () {
      expect(NodeExecuteType.producesJsonTextOutput('httpApi'), isTrue);
      expect(NodeExecuteType.producesJsonTextOutput('webhookTrigger'), isTrue);
      expect(NodeExecuteType.producesJsonTextOutput('noaAi'), isFalse);
    });

    test('isPrimaryCloudAi', () {
      expect(NodeExecuteType.isPrimaryCloudAi('aiText'), isTrue);
      expect(NodeExecuteType.isPrimaryCloudAi('aiImage'), isTrue);
      expect(NodeExecuteType.isPrimaryCloudAi('transcribe'), isFalse);
      expect(NodeExecuteType.isPrimaryCloudAi('caption'), isFalse);
    });
  });
}
