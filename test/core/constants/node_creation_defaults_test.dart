import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/node_config_values.dart';
import 'package:noa/core/constants/node_type_ids.dart';
import 'package:noa/core/constants/program_constants.dart';

void main() {
  group('populateDefaults integration nodes', () {
    test('httpApi gets saveAs and Content-Type header', () {
      final config = ProgramConstants.populateDefaults(NodeTypeIds.httpApi, {});
      expect(config['saveAs'], NodeConfigValues.apiResponseSaveAs);
      expect(config['headers'], isA<Map>());
      expect(
        (config['headers'] as Map)['Content-Type'],
        NodeConfigValues.httpHeaderContentTypeJson,
      );
    });

    test('n8n gets saveAs and Content-Type header', () {
      final config = ProgramConstants.populateDefaults(NodeTypeIds.n8n, {});
      expect(config['saveAs'], NodeConfigValues.apiResponseSaveAs);
      expect(
        (config['headers'] as Map)['Content-Type'],
        NodeConfigValues.httpHeaderContentTypeJson,
      );
      expect(config['method'], 'POST');
    });

    test('openclaw gets saveAs default', () {
      final config = ProgramConstants.populateDefaults(
        NodeTypeIds.openclaw,
        {},
      );
      expect(config['saveAs'], NodeConfigValues.openclawResultSaveAs);
    });

    test('createValidatedConfig keeps defaults when url is still empty', () {
      final result = ProgramConstants.createValidatedConfig(
        NodeTypeIds.n8n,
        {},
      );
      expect(result.isValid, isFalse);
      expect(result.normalizedConfig, isNotNull);
      expect(
        result.normalizedConfig!['saveAs'],
        NodeConfigValues.apiResponseSaveAs,
      );
      expect(
        (result.normalizedConfig!['headers'] as Map)['Content-Type'],
        NodeConfigValues.httpHeaderContentTypeJson,
      );
      expect(result.normalizedConfig!['method'], 'POST');
    });
  });

  group('populateDefaults microphone record duration', () {
    Map<String, dynamic> mic(Object? duration) =>
        ProgramConstants.populateDefaults(NodeTypeIds.deviceControl, {
          'category': NodeConfigValues.categoryMicrophone,
          'recordDuration': ?duration,
        });

    test('empty gets the default', () {
      expect(
        mic(null)['recordDuration'],
        NodeConfigValues.defaultRecordDurationSeconds,
      );
    });

    test('a value over the max shows the max the run uses', () {
      expect(
        mic('90')['recordDuration'],
        '${NodeConfigValues.maxRecordDurationSeconds}',
      );
    });

    test('a value within the max is kept', () {
      expect(mic('12')['recordDuration'], '12');
    });

    test('a template is left for the run to resolve', () {
      expect(
        mic('{{Settings.seconds}}')['recordDuration'],
        '{{Settings.seconds}}',
      );
    });
  });
}
