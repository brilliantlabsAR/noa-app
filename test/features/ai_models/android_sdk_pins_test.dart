import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/vas_platform_model_settings.dart';

void main() {
  test('Android passes no HF revision so the AndroidSDK 0.3 pin applies', () {
    // Host tests run as non-iOS: the Android branch.
    for (final id in ModelId.values) {
      expect(VasPlatformModelSettings.hfRevision(id), isEmpty, reason: '$id');
    }
  });
}
