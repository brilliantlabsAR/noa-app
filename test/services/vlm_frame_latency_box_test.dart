import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/utils/embedding_validation.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';

void main() {
  final t0 = DateTime(2026, 9, 17, 0, 30, 4);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  // Field frame #3 (17 Sep): deferred while awake, drained on standby,
  // caption held for its Gemma embedding, one record on the wire.
  VlmFrameLatencyRecord frame3() => VlmFrameLatencyRecord(
    frameIndex: 3,
    captureAt: t0,
    device: 'halo',
    jpegBytes: 35020,
    jpegAt: at(2100),
    rawSentAt: at(2600),
    clipGateAt: at(2610),
    clipStartAt: at(2620),
    clipEndAt: at(2651),
    sceneSimilarity: 0.64,
    sceneChanged: true,
    deferredAt: at(2655),
    pipelineStartAt: at(5159),
    vlmLoadStartAt: at(5169),
    captionStartAt: at(6050),
    captionEndAt: at(8150),
    ttftSeconds: 1.077,
    captionChars: 525,
    tokensPerSecond: 104.8,
    vlmParkStartAt: at(8150),
    vlmParkEndAt: at(8170),
    embedStartAt: at(8370),
    gemmaReadyAt: at(13234),
    gemmaWasWarm: false,
    embedEndAt: at(13534),
    embedDim: 768,
    publishedAt: at(13540),
    embedFingerprint: const EmbeddingWireFingerprint(
      head: [-0.1057, 0.025, 0.0272, 0.04],
      crc32: 0x1eb5566e,
      byteLength: 3072,
    ),
    outcome: VlmFrameOutcome.captioned,
  );

  test('stages split into transfer, load, inference and waiting', () {
    final r = frame3();
    expect(r.haloCaptureMs, 2100);
    expect(r.rawUploadMs, 500);
    expect(r.clipLoadMs, 10);
    expect(r.clipMs, 31);
    expect(r.queueWaitMs, 2504);
    expect(r.whisperUnloadMs, 10);
    expect(r.vlmLoadMs, 881);
    expect(r.captionTtftMs, 1077);
    expect(r.captionDecodeMs, 1023);
    expect(r.vlmParkMs, 20);
    expect(r.embedDrainWaitMs, 200);
    expect(r.gemmaLoadMs, 4864);
    expect(r.embedInferMs, 300);
    expect(r.recordSendMs, 6);

    expect(r.loadUnloadTotalMs, 10 + 10 + 881 + 20 + 4864);
    expect(r.inferenceTotalMs, 31 + 2100 + 300);
    expect(r.waitingTotalMs, 2504 + 200);
    expect(r.transferTotalMs, 2100 + 500 + 6);
    expect(r.shutterToPublishMs, 13540);
  });

  test('box labels each row by what it was and sums the buckets', () {
    final box = frame3().formatAsciiBox();
    expect(box, contains('[VLM FRAME LATENCY]'));
    expect(box, contains('Frame #3  •  halo  •  34 KB'));
    expect(box, contains('1. Halo capture + BLE'));
    expect(box, contains('(infer · sim 0.64, changed)'));
    expect(box, contains('(wait · deferred, gate blocked)'));
    expect(box, contains('6. Whisper unload'));
    expect(box, contains('(load · parked → ready)'));
    expect(box, contains('(infer · image encode, ttft)'));
    expect(box, contains('(infer · 525 ch @ 104.8 tok/s)'));
    expect(box, contains('(load · cold)'));
    expect(box, contains('(infer · dim 768)'));
    expect(box, contains('(transfer · caption + embedding)'));
    expect(box, contains('1eb5566e  (3072 B float32 LE)'));
    expect(box, contains('= Model load / unload'));
    expect(box, contains('= Shutter → record sent'));
    expect(box, isNot(contains('embedding sent')));
    for (final line in box.trimRight().split('\n')) {
      expect(line.runes.length, 76, reason: 'row width: $line');
    }
  });

  test('each log chunk stays under the iOS console line limit', () {
    for (final chunk in frame3().formatAsciiBoxChunks()) {
      expect(chunk.length, lessThan(900));
    }
  });

  test('caption-only frame marks the embedding rows as not used', () {
    final r = VlmFrameLatencyRecord(
      frameIndex: 5,
      captureAt: t0,
      device: 'halo',
      jpegBytes: 20000,
      jpegAt: at(2000),
      rawSentAt: at(2400),
      queuedAt: at(2500),
      pipelineStartAt: at(2500),
      vlmLoadStartAt: at(2510),
      captionStartAt: at(3000),
      captionEndAt: at(5000),
      publishedAt: at(5004),
      outcome: VlmFrameOutcome.captioned,
    );
    final box = r.formatAsciiBox();
    expect(box, contains('(not used)'));
    expect(box, contains('(transfer · caption only)'));
    expect(box, contains('(still armed for next frame)'));
    expect(r.recordSendMs, 4);
  });
}
