import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/controllers/livekit/livekit_agent_tts_streamer.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/services/tts_audio_service.dart';

class FakeTtsAudioService extends TtsAudioService {
  int speakCallCount = 0;
  String? lastSpokenText;
  int speakStreamCallCount = 0;
  Stream<String>? lastStream;
  List<String> receivedDeltas = [];
  int samplesToReturn = 16000;
  Completer<void>? streamDoneCompleter;
  bool cancelStreamHandle = false;

  @override
  bool build() => false;

  @override
  Future<TtsSpeechHandle> speak(String text) async {
    speakCallCount++;
    lastSpokenText = text;
    final handle = TtsSpeechHandle.noOp();
    handle.totalSamples = samplesToReturn;
    return handle;
  }

  @override
  Future<TtsSpeechHandle> speakStream(Stream<String> textDeltas) async {
    speakStreamCallCount++;
    lastStream = textDeltas;
    final handle = TtsSpeechHandle.noOp();
    handle.totalSamples = samplesToReturn;
    if (cancelStreamHandle) {
      await handle.cancel();
    }
    textDeltas.listen(
      (delta) {
        receivedDeltas.add(delta);
      },
      onDone: () {
        streamDoneCompleter?.complete();
      },
    );
    return handle;
  }
}

class FakeChatOverlayNotifier extends ChatOverlayNotifier {
  int settleCalls = 0;
  int scrubCalls = 0;

  @override
  ChatOverlayData build() => const ChatOverlayData();

  @override
  void settleLiveCinematicReply() {
    settleCalls++;
  }

  @override
  void scrubAgentThinkingOrphans({String? keepMessageId}) {
    scrubCalls++;
  }
}

final testStreamerProvider = Provider<LiveKitAgentTtsStreamer>((ref) {
  return LiveKitAgentTtsStreamer(ref: ref);
});

void main() {
  late ProviderContainer container;
  late FakeTtsAudioService fakeTts;
  late FakeChatOverlayNotifier fakeOverlay;
  late LiveKitAgentTtsStreamer streamer;

  setUp(() {
    fakeTts = FakeTtsAudioService();
    fakeOverlay = FakeChatOverlayNotifier();
    container = ProviderContainer(
      overrides: [
        ttsAudioServiceProvider.overrideWith(() => fakeTts),
        chatOverlayNotifierProvider.overrideWith(() => fakeOverlay),
      ],
    );
    streamer = container.read(testStreamerProvider);
  });

  tearDown(() {
    container.dispose();
  });

  test('ensureStream starts stream and forwards deltas', () async {
    streamer.ensureStream('seg-1');

    expect(streamer.isStreaming, isTrue);
    expect(streamer.hasHandledVoiceReply, isTrue);
    expect(streamer.activeSegmentId, 'seg-1');
    expect(fakeTts.speakStreamCallCount, 1);

    streamer.addDelta('Hello ');
    streamer.addDelta('world!');

    await Future<void>.delayed(Duration.zero);
    expect(fakeTts.receivedDeltas, ['Hello ', 'world!']);
  });

  test(
    'segment rollover maintains existing speakStream without aborting',
    () async {
      streamer.ensureStream('seg-1');
      expect(fakeTts.speakStreamCallCount, 1);

      // Rollover to seg-2 mid-flight
      streamer.ensureStream('seg-2');
      expect(streamer.activeSegmentId, 'seg-2');
      expect(
        fakeTts.speakStreamCallCount,
        1,
      ); // Still 1! No second stream started

      streamer.addDelta('Rolled delta');
      await Future<void>.delayed(Duration.zero);
      expect(fakeTts.receivedDeltas, ['Rolled delta']);
    },
  );

  test(
    'finalize closes stream, settles overlay, and returns samples',
    () async {
      fakeTts.samplesToReturn = 24000;
      streamer.ensureStream('seg-1');
      streamer.addDelta('Chunk');

      final samples = await streamer.finalize(settleCinematic: true);

      expect(samples, 24000);
      expect(streamer.isStreaming, isFalse);
      expect(streamer.activeSegmentId, isNull);
      expect(fakeOverlay.settleCalls, 1);
      expect(fakeOverlay.scrubCalls, 1);

      // Calling finalize again should return same samples idempotently without re-settling
      final samples2 = await streamer.finalize(settleCinematic: true);
      expect(samples2, 24000);
      expect(fakeOverlay.settleCalls, 1);
    },
  );

  test(
    'injectTailIfNeeded appends suffix when chat text exceeds streaming text',
    () async {
      streamer.ensureStream('seg-1');
      streamer.lastCumulativeText = 'Hello';

      streamer.injectTailIfNeeded('Hello world from chat');

      await Future<void>.delayed(Duration.zero);
      expect(fakeTts.receivedDeltas, [' world from chat']);
      expect(streamer.lastCumulativeText, 'Hello world from chat');
    },
  );

  test('injectTailIfNeeded ignores when complete text matches or does not start with last', () async {
    streamer.ensureStream('seg-1');
    streamer.lastCumulativeText = 'Hello world';

    streamer.injectTailIfNeeded('Hello world');
    streamer.injectTailIfNeeded('Different prefix entirely');

    await Future<void>.delayed(Duration.zero);
    expect(fakeTts.receivedDeltas, isEmpty);
  });

  test('fallbackSpeakIfNeeded speaks completeText when streaming produced 0 samples', () async {
    fakeTts.samplesToReturn = 0;
    streamer.ensureStream('seg-1');

    await streamer.fallbackSpeakIfNeeded('Fallback full text response');

    expect(fakeTts.speakCallCount, 1);
    expect(fakeTts.lastSpokenText, 'Fallback full text response');
  });

  test('fallbackSpeakIfNeeded does NOT speak fallback if streaming produced audio samples', () async {
    fakeTts.samplesToReturn = 16000;
    streamer.ensureStream('seg-1');

    await streamer.fallbackSpeakIfNeeded('Some reply');

    expect(fakeTts.speakCallCount, 0);
  });

  test('fallbackSpeakIfNeeded does NOT speak fallback if stream was cancelled (e.g. barge-in)', () async {
    fakeTts.samplesToReturn = 0;
    fakeTts.cancelStreamHandle = true;
    streamer.ensureStream('seg-1');

    await streamer.fallbackSpeakIfNeeded('Fallback full text response');

    expect(fakeTts.speakCallCount, 0);
  });

  test(
    'onAgentListening keeps stream open while speaking is in flight',
    () async {
      streamer.ensureStream('seg-1');
      await streamer.onAgentListening();

      // Stream should still be open
      expect(streamer.isStreaming, isTrue);
      streamer.addDelta('Late delta after listening');
      await Future<void>.delayed(Duration.zero);
      expect(fakeTts.receivedDeltas, ['Late delta after listening']);
    },
  );

  test('reset cleans up state and allows fresh stream on next turn', () async {
    streamer.ensureStream('seg-1');
    streamer.addDelta('chunk 1');
    streamer.reset();

    expect(streamer.isStreaming, isFalse);
    expect(streamer.hasHandledVoiceReply, isFalse);
    expect(streamer.activeSegmentId, isNull);
    expect(streamer.lastCumulativeText, '');

    // Next turn
    streamer.ensureStream('seg-next');
    expect(streamer.activeSegmentId, 'seg-next');
    expect(fakeTts.speakStreamCallCount, 2);
  });
}
