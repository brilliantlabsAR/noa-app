import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/utils/case_normalize.dart';

void main() {
  group('CaseNormalize.snakeToCamel', () {
    test('converts snake_case node types', () {
      expect(CaseNormalize.snakeToCamel('noa_ai'), 'noaAi');
      expect(CaseNormalize.snakeToCamel('ai_image_edit'), 'aiImageEdit');
    });
  });

  group('CaseNormalize.normalizeNodeType — cloud AI consolidation', () {
    test('folds deprecated AI types into primary cloud nodes', () {
      expect(CaseNormalize.normalizeNodeType('aiText'), 'noaAi');
      expect(CaseNormalize.normalizeNodeType('ai_text'), 'noaAi');
      expect(CaseNormalize.normalizeNodeType('aiTranslate'), 'noaAi');
      expect(CaseNormalize.normalizeNodeType('aiTool'), 'noaAi');
      expect(CaseNormalize.normalizeNodeType('aiImage'), 'aiImageEdit');
      expect(CaseNormalize.normalizeNodeType('ai_image'), 'aiImageEdit');
      expect(CaseNormalize.normalizeNodeType('aiHandleMultimodal'), 'noaAi');
    });

    test('keeps primary cloud and on-device speech types', () {
      expect(CaseNormalize.normalizeNodeType('noaAi'), 'noaAi');
      expect(CaseNormalize.normalizeNodeType('aiImageEdit'), 'aiImageEdit');
      expect(CaseNormalize.normalizeNodeType('tts'), 'tts');
      expect(CaseNormalize.normalizeNodeType('stt'), 'stt');
      expect(CaseNormalize.normalizeNodeType('transcribe'), 'stt');
    });

    test('keeps on-device vision type', () {
      expect(CaseNormalize.normalizeNodeType('caption'), 'caption');
      expect(CaseNormalize.isOnDeviceVision('caption'), isTrue);
      expect(CaseNormalize.isOnDeviceVision('stt'), isFalse);
      expect(CaseNormalize.isOnDeviceSpeech('caption'), isFalse);
    });
  });

  group('ProgramConstants.normalizeNodePayload', () {
    test('migrates aiText config to noaAi', () {
      final normalized = ProgramConstants.normalizeNodePayload('aiText', {
        'userPrompt': 'Hello world',
      });
      expect(normalized.type, 'noaAi');
      expect(normalized.config['prompt'], 'Hello world');
    });

    test('migrates aiImage config to aiImageEdit', () {
      final normalized = ProgramConstants.normalizeNodePayload('aiImage', {
        'prompt': 'A cute cat',
      });
      expect(normalized.type, 'aiImageEdit');
      expect(normalized.config['saveAs'], 'imageBytes');
    });
  });

  group('NodeTypeIds primary lists', () {
    test('primaryCloudAi matches CaseNormalize.primaryCloudAiTypes', () {
      expect(
        NodeTypeIds.primaryCloudAi.toSet(),
        CaseNormalize.primaryCloudAiTypes,
      );
    });

    test('onDeviceSpeech / onDeviceVision match CaseNormalize sets', () {
      expect(
        NodeTypeIds.onDeviceSpeech.toSet(),
        CaseNormalize.onDeviceSpeechTypes,
      );
      expect(
        NodeTypeIds.onDeviceVision.toSet(),
        CaseNormalize.onDeviceVisionTypes,
      );
    });
  });
}
