import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/program_constants.dart';
import 'package:noa/core/utils/program_config_migrate.dart';

void main() {
  group('ProgramConfigMigrate', () {
    test('migrates enum values', () {
      final out = ProgramConfigMigrate.migrateConfig({
        'displayAction': 'show_text',
        'saveAs': 'noa_result',
      });

      expect(out['displayAction'], 'showText');
      expect(out['saveAs'], 'noaResult');
    });

    test('legacyFieldKeys is empty after the Narrative AI removal', () {
      expect(ProgramConfigMigrate.legacyFieldKeys, isEmpty);
    });

    test('migrates template strings', () {
      expect(
        ProgramConfigMigrate.migrateTemplateString('{{noa_result}}'),
        '{{noaResult}}',
      );
      expect(
        ProgramConfigMigrate.migrateTemplateString('{{Camera.noa_result}}'),
        '{{Camera.noaResult}}',
      );
    });

    test('normalizeNodePayload applies migration before validation', () {
      final result = ProgramConstants.normalizeNodePayload('noaAi', {
        'prompt': 'What do you see?',
        'saveAs': 'noa_result',
      });

      expect(result.type, 'noaAi');
      expect(result.config['prompt'], 'What do you see?');
      expect(result.config['saveAs'], 'noaResult');

      final validation = ProgramConstants.validateNodeConfig(
        result.type,
        result.config,
      );
      expect(validation.isValid, isTrue, reason: validation.errors.join('; '));
    });

    test('legacyValues rewrites config field tokens not node types', () {
      expect(ProgramConfigMigrate.legacyValues.containsKey('trigger'), isFalse);
      expect(ProgramConfigMigrate.legacyValues.containsKey('waitFor'), isFalse);
      expect(ProgramConfigMigrate.legacyValues.containsKey('loop'), isFalse);
      expect(ProgramConfigMigrate.legacyValues['wait_for_tap'], 'waitForTap');
    });

    test('migrates legacy device tap config values', () {
      expect(ProgramConfigMigrate.legacyValues['device_tap'], 'tap');
      expect(
        ProgramConfigMigrate.legacyValues['device_double_tap'],
        'doubleTap',
      );
      expect(ProgramConfigMigrate.migrateTemplateString('device_tap'), 'tap');
    });

    test('validateNodeConfig accepts legacy displayAction after migrate', () {
      final validation = ProgramConstants.validateNodeConfig('deviceControl', {
        'category': 'display',
        'displayAction': 'show_text',
        'textInputPath': '{{noa_result}}',
      });
      expect(validation.isValid, isTrue, reason: validation.errors.join('; '));
      expect(
        validation.normalizedConfig?['displayAction'],
        NodeConfigValues.displayShowText,
      );
    });
  });
}
