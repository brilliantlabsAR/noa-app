import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_id.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/services/voice/session_connect_model_gate.dart';

void main() {
  group('SessionConnectModelGate activity labels', () {
    test('download percent clamps below 100 and never Ready early', () {
      const status = ModelStatus(
        phase: ModelPhase.loading,
        progress: 0.994,
        activity: ModelActivity.downloading,
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          status,
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Downloading…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetailProgress(
          ModelId.tts,
          status,
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        '99%',
      );
      expect(
        SessionConnectModelGate.resolveActivity(
          ModelId.tts,
          status,
          onDisk: false,
        ),
        ModelActivity.downloading,
      );
    });

    test('unpacking and preparing show SDK phases and engine counts', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.unpacking,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Unpacking…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.preparing,
            engineIndex: 2,
            engineCount: 4,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Preparing… 2/4',
      );
    });

    test('compiling includes engine counters when present', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            progress: 0.99,
            activity: ModelActivity.compiling,
            engineIndex: 2,
            engineCount: 4,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Compiling… 2/4',
      );
    });

    test('near-complete download resolves to compiling', () {
      const status = ModelStatus(
        phase: ModelPhase.loading,
        progress: 0.99,
        activity: ModelActivity.compiling,
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          status,
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Compiling…',
      );
    });

    test('warming up and unloading stay truthful', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            progress: 1.0,
            activity: ModelActivity.warmingUp,
          ),
          onDisk: true,
          satisfied: false,
          isFocus: true,
        ),
        'Warming up…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.unloading,
          ),
          onDisk: true,
          satisfied: false,
          isFocus: true,
        ),
        'Unloading…',
      );
    });

    test('error detail wins over satisfied Ready', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.vlm,
          const ModelStatus(
            phase: ModelPhase.error,
            errorMessage: 'startModel stalled',
          ),
          onDisk: true,
          satisfied: true,
          isFocus: true,
        ),
        'Error',
      );
    });

    test('satisfied always Ready regardless of stale progress', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            progress: 0.5,
            activity: ModelActivity.downloading,
          ),
          onDisk: false,
          satisfied: true,
          isFocus: true,
        ),
        'Ready',
      );
    });

    test('loading activity is Loading not Downloading', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.smartTurn,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.loading,
          ),
          onDisk: true,
          satisfied: false,
          isFocus: true,
        ),
        'Loading…',
      );
    });

    test('Play pack parked phases show Wi-Fi / confirm copy', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.waitingForWifi,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Waiting for Wi-Fi…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.waitingForConfirmation,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Confirm download…',
      );
    });

    test('Apple BA wait and retry show Stage-style copy', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.waitingForNetwork,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Waiting for network…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.retrying,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Retrying…',
      );
      // Phase banner uses the same activity map ("Retrying $name download…")
      // — not "Connection changed". BA can emit retrying without a Wi‑Fi flip.
    });

    test('download percent stays separate from SDK byte counts', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            progress: 0.5,
            activity: ModelActivity.downloading,
            downloadedBytes: 50 * 1024 * 1024,
            totalBytes: 100 * 1024 * 1024,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Downloading…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetailProgress(
          ModelId.tts,
          const ModelStatus(
            phase: ModelPhase.loading,
            progress: 0.5,
            activity: ModelActivity.downloading,
            downloadedBytes: 50 * 1024 * 1024,
            totalBytes: 100 * 1024 * 1024,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        '50%',
      );
    });

    test(
      'phase headline stable across progress ticks; progress label moves',
      () {
        const at40 = ModelStatus(
          phase: ModelPhase.loading,
          progress: 0.4,
          activity: ModelActivity.downloading,
        );
        const at50 = ModelStatus(
          phase: ModelPhase.loading,
          progress: 0.5,
          activity: ModelActivity.downloading,
        );
        expect(
          SessionConnectModelGate.connectUiModelDetail(
            ModelId.whisper,
            at40,
            onDisk: false,
            satisfied: false,
            isFocus: true,
          ),
          SessionConnectModelGate.connectUiModelDetail(
            ModelId.whisper,
            at50,
            onDisk: false,
            satisfied: false,
            isFocus: true,
          ),
        );
        expect(
          SessionConnectModelGate.connectUiModelDetailProgress(
            ModelId.whisper,
            at40,
            onDisk: false,
            satisfied: false,
            isFocus: true,
          ),
          '40%',
        );
        expect(
          SessionConnectModelGate.connectUiModelDetailProgress(
            ModelId.whisper,
            at50,
            onDisk: false,
            satisfied: false,
            isFocus: true,
          ),
          '50%',
        );
      },
    );

    test('activity change updates detail without percent', () {
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.retrying,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Retrying…',
      );
      expect(
        SessionConnectModelGate.connectUiModelDetailProgress(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.retrying,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        isNull,
      );
      expect(
        SessionConnectModelGate.connectUiModelDetail(
          ModelId.whisper,
          const ModelStatus(
            phase: ModelPhase.loading,
            activity: ModelActivity.compiling,
            engineIndex: 1,
            engineCount: 3,
          ),
          onDisk: false,
          satisfied: false,
          isFocus: true,
        ),
        'Compiling… 1/3',
      );
    });

    test(
      'non-focus row stays Waiting even if another model is downloading',
      () {
        expect(
          SessionConnectModelGate.connectUiModelDetail(
            ModelId.tts,
            const ModelStatus(
              phase: ModelPhase.loading,
              progress: 0.4,
              activity: ModelActivity.downloading,
            ),
            onDisk: false,
            satisfied: false,
            isFocus: false,
          ),
          'Waiting',
        );
      },
    );

    test('focus prefers first loading model in list order', () {
      final registry = <ModelId, ModelStatus>{
        ModelId.vad: const ModelStatus(
          phase: ModelPhase.loading,
          activity: ModelActivity.downloading,
          progress: 0.2,
        ),
        ModelId.tts: const ModelStatus(
          phase: ModelPhase.loading,
          activity: ModelActivity.downloading,
          progress: 0.8,
        ),
      };
      expect(
        SessionConnectModelGate.connectUiFocusModelIdForOrder(registry, [
          ModelId.vad,
          ModelId.wakeWord,
          ModelId.tts,
        ]),
        ModelId.vad,
      );
    });
  });

  group('SessionConnectModelGate combined progress', () {
    const ready = ModelStatus(phase: ModelPhase.ready);

    test('averages all listed models — 100% is not the early group only', () {
      final registry = <ModelId, ModelStatus>{
        ModelId.vad: ready,
        ModelId.wakeWord: ready,
        ModelId.tts: const ModelStatus(
          phase: ModelPhase.loading,
          activity: ModelActivity.downloading,
          progress: 0.4,
        ),
      };
      final progress = SessionConnectModelGate.connectUiWeightedProgress(
        registry,
        const [ModelId.vad, ModelId.wakeWord, ModelId.tts],
      );
      expect(progress, closeTo((1 + 1 + 0.4) / 3, 0.001));
      expect(progress, lessThan(1.0));
    });

    test('caps below 100% until every listed model is satisfied', () {
      final registry = <ModelId, ModelStatus>{
        ModelId.vad: ready,
        ModelId.whisper: ready,
        ModelId.speakerId: ready,
        ModelId.tts: const ModelStatus(
          phase: ModelPhase.loading,
          activity: ModelActivity.downloading,
          progress: 0.99,
        ),
      };
      final progress = SessionConnectModelGate.connectUiWeightedProgress(
        registry,
        const [ModelId.vad, ModelId.whisper, ModelId.speakerId, ModelId.tts],
      );
      expect(progress, 0.99);
      expect(progress, lessThan(1.0));
    });
  });
}
