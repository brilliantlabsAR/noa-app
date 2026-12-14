import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit_controller.dart';

void main() {
  test(
    'photo interval is 60s capturing and 30s conversing for all devices',
    () {
      expect(
        LiveKitConfig.photoIntervalSecondsFor(SessionPhase.capturing),
        LiveKitConfig.photoCapturingIntervalSeconds,
      );
      expect(LiveKitConfig.photoCapturingIntervalSeconds, 60);
      expect(
        LiveKitConfig.photoIntervalSecondsFor(SessionPhase.conversing),
        LiveKitConfig.photoConversingIntervalSeconds,
      );
      expect(LiveKitConfig.photoConversingIntervalSeconds, 30);
    },
  );
}
