import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/vlm_frame_latency_tracker.dart';

void main() {
  test('session counters survive history and track each outcome', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final tracker = container.read(vlmFrameLatencyTrackerProvider.notifier);

    final a = DateTime(2026, 9, 17, 1);
    final b = a.add(const Duration(seconds: 60));
    final c = b.add(const Duration(seconds: 60));
    for (final t in [a, b, c]) {
      tracker.startFrame(captureAt: t, device: 'halo', jpegBytes: 1000);
      tracker.recordRawSent(t);
    }
    tracker.recordClipEnd(captureAt: a, similarity: 0.95, changed: false);
    tracker.recordPublished(b, embeddingAttached: true);
    tracker.recordPublished(c);
    tracker.recordOutcome(captureAt: c, outcome: VlmFrameOutcome.failed);

    final counters = container.read(vlmFrameLatencyTrackerProvider).counters;
    expect(counters.captured, 3);
    expect(counters.rawUploaded, 3);
    expect(counters.clipSkipped, 1);
    expect(counters.sentWithEmbedding, 1);
    expect(counters.sentCaptionOnly, 1);
    expect(counters.failed, 1);

    tracker.clear();
    expect(container.read(vlmFrameLatencyTrackerProvider).counters.captured, 0);
  });
}
