import 'package:flutter_test/flutter_test.dart';
import 'package:qlip_sdk/qlip_sdk.dart';

void main() {
  group('ModelLoadPhase.parse', () {
    test('accepts iOS camel names and Android snake parked phases', () {
      expect(ModelLoadPhase.parse('downloading'), ModelLoadPhase.downloading);
      expect(ModelLoadPhase.parse('compiling'), ModelLoadPhase.compiling);
      expect(
        ModelLoadPhase.parse('waiting_for_wifi'),
        ModelLoadPhase.waitingForWifi,
      );
      expect(
        ModelLoadPhase.parse('waiting_for_confirmation'),
        ModelLoadPhase.waitingForConfirmation,
      );
      expect(
        ModelLoadPhase.parse('waitingForWifi'),
        ModelLoadPhase.waitingForWifi,
      );
      expect(
        ModelLoadPhase.parse('waiting_for_network'),
        ModelLoadPhase.waitingForNetwork,
      );
      expect(ModelLoadPhase.parse('retrying'), ModelLoadPhase.retrying);
      expect(
        ModelLoadPhase.parse('waitingForNetwork'),
        ModelLoadPhase.waitingForNetwork,
      );
      expect(ModelLoadPhase.parse('nope'), ModelLoadPhase.unknown);
    });

    test('Play waiting stays isolated from Apple BA recovering', () {
      expect(ModelLoadPhase.waitingForWifi.isPlayWaiting, isTrue);
      expect(ModelLoadPhase.waitingForConfirmation.isWaiting, isTrue);
      expect(ModelLoadPhase.waitingForNetwork.isWaiting, isFalse);
      expect(ModelLoadPhase.retrying.isPlayWaiting, isFalse);
      expect(ModelLoadPhase.waitingForNetwork.isBaRecovering, isTrue);
      expect(ModelLoadPhase.retrying.isBaRecovering, isTrue);
      expect(ModelLoadPhase.waitingForWifi.isBaRecovering, isFalse);
    });
  });

  group('ModelLoadStatus.fromMap', () {
    test('Apple compiling map has phases and engines, not bytes', () {
      final status = ModelLoadStatus.fromMap({
        'model_name': 'whisper',
        'phase': 'compiling',
        'progress': 0.5,
        'engine_index': 2,
        'engine_count': 4,
      });
      expect(status.phase, ModelLoadPhase.compiling);
      expect(status.engineIndex, 2);
      expect(status.engineCount, 4);
      expect(status.downloadedBytes, isNull);
      expect(status.totalBytes, isNull);
    });

    test('reads byte counters when present', () {
      final status = ModelLoadStatus.fromMap({
        'model_name': 'neutts',
        'phase': 'downloading',
        'progress': 0.4,
        'downloaded_bytes': 120,
        'total_bytes': 300,
      });
      expect(status.modelName, 'neutts');
      expect(status.phase, ModelLoadPhase.downloading);
      expect(status.progress, 0.4);
      expect(status.downloadedBytes, 120);
      expect(status.totalBytes, 300);
    });

    test('Apple BA tick reads bytes without phase', () {
      final status = ModelLoadStatus.fromMap({
        'model_name': 'whisper',
        'progress': 0.25,
        'downloaded_bytes': 12 * 1024 * 1024,
        'total_bytes': 48 * 1024 * 1024,
      });
      expect(status.phase, ModelLoadPhase.unknown);
      expect(status.progress, 0.25);
      expect(status.downloadedBytes, 12 * 1024 * 1024);
      expect(status.totalBytes, 48 * 1024 * 1024);
    });
  });

  test('ModelUnavailableException keeps message user-facing', () {
    final e = ModelUnavailableException(
      message: 'Model isn\'t available',
      modelName: 'neutts',
      detail: 'empty engines dir',
    );
    expect(e.message, "Model isn't available");
    expect(e.toString(), contains('empty engines dir'));
  });
}
