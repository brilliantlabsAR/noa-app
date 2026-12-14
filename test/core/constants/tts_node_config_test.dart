import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/program_constants.dart';

void main() {
  group('TtsNodeConfig', () {
    test('does not require textInputPath alone', () {
      expect(ProgramConstants.getRequiredFields(NodeTypeIds.tts), isEmpty);
    });

    test('valid when only typed text is set', () {
      final result = ProgramConstants.validateNodeConfig(NodeTypeIds.tts, {
        NodeFieldKeys.text: 'Hello from Noa',
      });
      expect(result.isValid, isTrue, reason: result.errors.join('; '));
    });

    test('valid when only Text Source is set', () {
      final result = ProgramConstants.validateNodeConfig(NodeTypeIds.tts, {
        NodeFieldKeys.textInputPath: '{{noa_result}}',
      });
      expect(result.isValid, isTrue, reason: result.errors.join('; '));
    });

    test('valid when both are set — source is preferred at runtime', () {
      expect(
        ProgramConstants.ttsHasSpeakableInput({
          NodeFieldKeys.textInputPath: '{{transcript}}',
          NodeFieldKeys.text: 'fallback',
        }),
        isTrue,
      );
      final result = ProgramConstants.validateNodeConfig(NodeTypeIds.tts, {
        NodeFieldKeys.textInputPath: '{{transcript}}',
        NodeFieldKeys.text: 'fallback',
      });
      expect(result.isValid, isTrue, reason: result.errors.join('; '));
    });

    test('invalid when neither typed text nor Text Source is set', () {
      final result = ProgramConstants.validateNodeConfig(NodeTypeIds.tts, {});
      expect(result.isValid, isFalse);
      expect(result.errors, isNotEmpty);
    });

    test('invalid when both fields are blank strings', () {
      final result = ProgramConstants.validateNodeConfig(NodeTypeIds.tts, {
        NodeFieldKeys.textInputPath: '  ',
        NodeFieldKeys.text: '',
      });
      expect(result.isValid, isFalse);
    });
  });
}
