import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/program_constants.dart';

/// Backend Django `PROGRAM_NODE_TYPES` — keep in sync with server config.
const backendProgramNodeTypes = [
  'webhookTrigger',
  'deviceControl',
  'httpApi',
  'n8n',
  'openclaw',
  'noaAi',
  'aiImageEdit',
  'aiText',
  'aiImage',
  'aiTool',
  'aiTranslate',
  'tts',
  'stt',
  'caption',
  'playMedia',
  'saveFile',
  'transcribe',
  'pickFile',
  'teleprompter',
  'liveCaptions',
  'liveTranslator',
];

void main() {
  test('NodeTypeIds.all matches backend PROGRAM_NODE_TYPES', () {
    expect(NodeTypeIds.all, backendProgramNodeTypes);
    expect(ProgramConstants.typeOptions, backendProgramNodeTypes);
  });

  test('validateTypeAlignment passes', () {
    final result = ProgramConstants.validateTypeAlignment();
    expect(result.isValid, isTrue, reason: result.errors.join('; '));
    expect(result.warnings, isEmpty, reason: result.warnings.join('; '));
  });
}
