import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_progress_activity.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

void main() {
  group('ModelProgressActivity.fromSdkProgress', () {
    test('Android stays Downloading until 99% even after Loading UI flip', () {
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.loading,
          progress: 0.33,
          isIos: false,
        ),
        ModelActivity.downloading,
      );
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.downloading,
          progress: 0.99,
          isIos: false,
        ),
        ModelActivity.loading,
      );
    });

    test('iOS progress-only ticks never invent Compiling', () {
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.downloading,
          progress: 0.99,
          isIos: true,
        ),
        ModelActivity.downloading,
      );
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.unpacking,
          progress: 1.0,
          isIos: true,
        ),
        ModelActivity.unpacking,
      );
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.compiling,
          progress: 0.5,
          isIos: true,
        ),
        ModelActivity.compiling,
      );
    });
  });

  group('ModelProgressActivity.fromSdkLoadStatus', () {
    test('maps iOS phases onto ModelActivity', () {
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.downloading,
        ),
        ModelActivity.downloading,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.unpacking,
        ),
        ModelActivity.unpacking,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.unpacking,
          phase: ModelLoadPhase.preparing,
        ),
        ModelActivity.preparing,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.preparing,
          phase: ModelLoadPhase.compiling,
        ),
        ModelActivity.compiling,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.compiling,
          phase: ModelLoadPhase.loading,
        ),
        ModelActivity.loading,
      );
    });

    test('maps Android parked Play-pack phases', () {
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.waitingForWifi,
          isAndroid: true,
        ),
        ModelActivity.waitingForWifi,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.waitingForConfirmation,
          isAndroid: true,
        ),
        ModelActivity.waitingForConfirmation,
      );
    });

    test('Apple path ignores Play waiting phases', () {
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.waitingForWifi,
        ),
        isNull,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.compiling,
          phase: ModelLoadPhase.compiling,
        ),
        ModelActivity.compiling,
      );
    });

    test('maps Apple Background Assets wait and retry on every platform', () {
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.waitingForNetwork,
        ),
        ModelActivity.waitingForNetwork,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.waitingForNetwork,
          phase: ModelLoadPhase.retrying,
        ),
        ModelActivity.retrying,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.downloading,
          phase: ModelLoadPhase.waitingForNetwork,
          isAndroid: true,
        ),
        ModelActivity.waitingForNetwork,
      );
    });

    test('Android progress ticks leave parked wait for downloading', () {
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.waitingForWifi,
          progress: 0.2,
          isIos: false,
        ),
        ModelActivity.downloading,
      );
    });

    test('iOS progress ticks leave BA wait/retry for downloading', () {
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.waitingForNetwork,
          progress: 0.2,
          isIos: true,
        ),
        ModelActivity.downloading,
      );
      expect(
        ModelProgressActivity.fromSdkProgress(
          prior: ModelActivity.retrying,
          progress: 0.4,
          isIos: true,
        ),
        ModelActivity.downloading,
      );
    });

    test(
      'ready and unknown return null so Noa keeps ownership / heuristic',
      () {
        expect(
          ModelProgressActivity.fromSdkLoadStatus(
            prior: ModelActivity.loading,
            phase: ModelLoadPhase.ready,
          ),
          isNull,
        );
        expect(
          ModelProgressActivity.fromSdkLoadStatus(
            prior: ModelActivity.downloading,
            phase: ModelLoadPhase.unknown,
          ),
          isNull,
        );
      },
    );

    test('does not overwrite warmingUp or unloading', () {
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.warmingUp,
          phase: ModelLoadPhase.compiling,
        ),
        ModelActivity.warmingUp,
      );
      expect(
        ModelProgressActivity.fromSdkLoadStatus(
          prior: ModelActivity.unloading,
          phase: ModelLoadPhase.downloading,
        ),
        ModelActivity.unloading,
      );
    });
  });
}
