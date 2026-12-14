import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/programs/guided/widgets/guided_upstream_run_prompt.dart';

void main() {
  group('shouldShowUpstreamRunPrompt helpers', () {
    test('isStaticBinaryTemplate detects imageBytes', () {
      expect(isStaticBinaryTemplate('{{imageBytes}}'), isTrue);
      expect(isStaticBinaryTemplate('{{api_response.imageBytes}}'), isTrue);
      expect(isStaticBinaryTemplate('{{api_response.body.message}}'), isFalse);
    });

    test('templateNeedsLiveJsonRun detects api paths', () {
      // Old snake_case names are migrated to these on load.
      expect(templateNeedsLiveJsonRun('{{apiResponse}}'), isTrue);
      expect(templateNeedsLiveJsonRun('{{apiResponse.body.message}}'), isTrue);
      expect(templateNeedsLiveJsonRun('{{openclawResult.response}}'), isTrue);
      expect(templateNeedsLiveJsonRun('{{webhookPayload.order}}'), isTrue);
      expect(templateNeedsLiveJsonRun('{{imageBytes}}'), isFalse);
      expect(templateNeedsLiveJsonRun('{{displayResult.text}}'), isFalse);
    });

    test('a custom Save As name of an API step counts too', () {
      expect(templateNeedsLiveJsonRun('{{weather}}'), isFalse);
      expect(
        templateNeedsLiveJsonRun('{{weather}}', apiRoots: {'weather'}),
        isTrue,
      );
      expect(
        templateNeedsLiveJsonRun('{{weather.temp}}', apiRoots: {'weather'}),
        isTrue,
      );
    });
  });
}
