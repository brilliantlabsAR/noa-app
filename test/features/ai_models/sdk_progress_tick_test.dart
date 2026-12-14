import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/utils/sdk_progress_tick.dart';

void main() {
  group('SdkProgressTick.hasBytes', () {
    test('true when either counter is set', () {
      expect(SdkProgressTick.hasBytes(1, null), isTrue);
      expect(SdkProgressTick.hasBytes(null, 2), isTrue);
      expect(SdkProgressTick.hasBytes(1, 2), isTrue);
      expect(SdkProgressTick.hasBytes(null, null), isFalse);
    });
  });

  group('SdkProgressTick.shouldPublish', () {
    test('publishes at 1% steps and on complete', () {
      expect(
        SdkProgressTick.shouldPublish(progress: 0.004, lastKnownPct: 0),
        isFalse,
      );
      expect(
        SdkProgressTick.shouldPublish(progress: 0.02, lastKnownPct: 0),
        isTrue,
      );
      expect(
        SdkProgressTick.shouldPublish(progress: 1.0, lastKnownPct: 99),
        isTrue,
      );
    });

    test('publishes when downloaded bytes move at the same percent', () {
      expect(
        SdkProgressTick.shouldPublish(
          progress: 0.004,
          lastKnownPct: 0,
          downloadedBytes: 50,
          priorDownloadedBytes: 40,
        ),
        isTrue,
      );
      expect(
        SdkProgressTick.shouldPublish(
          progress: 0.004,
          lastKnownPct: 0,
          downloadedBytes: 40,
          priorDownloadedBytes: 40,
        ),
        isFalse,
      );
    });
  });
}
