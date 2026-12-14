import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/voice_session_mode.dart';
import 'package:noa/services/voice/whisper_stream_session.dart';

class _FakeSdk {
  final chunks = StreamController<Map<String, dynamic>>();
  final appended = <List<double>>[];
  Map<String, dynamic>? options;
  int finishCalls = 0;
  int cancelCalls = 0;
  int appendedBeforeFinish = -1;
  Completer<void>? appendGate;
  Object? appendError;
  bool emitFinal = true;
  String finalText = 'hello world';
  bool autoStart = true;
  void Function()? startNative;

  WhisperStreamSession session() {
    return WhisperStreamSession(
      streamId: 's1',
      open: (id, o, onStarted) {
        options = o;
        startNative = onStarted;
        if (autoStart) {
          onStarted();
        }
        return chunks.stream;
      },
      append: (id, samples) async {
        final error = appendError;
        if (error != null) {
          throw error;
        }
        appended.add(List<double>.of(samples));
        final gate = appendGate;
        if (gate != null) {
          await gate.future;
        }
      },
      finish: (id) async {
        finishCalls++;
        appendedBeforeFinish = appended.length;
        if (emitFinal) {
          chunks.add({'kind': 'final', 'delta': finalText, 'is_final': true});
        }
      },
      cancel: (id) async {
        cancelCalls++;
      },
    );
  }
}

Future<void> _flush() async {
  for (var i = 0; i < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('streams on full on-device when enabled, on every platform', () {
    expect(
      WhisperStreamSession.shouldStream(
        enabled: true,
        mode: VoiceSessionMode.fullOnDevice,
      ),
      isTrue,
    );
    expect(
      WhisperStreamSession.shouldStream(
        enabled: true,
        mode: VoiceSessionMode.hybridListening,
      ),
      isFalse,
    );
    expect(
      WhisperStreamSession.shouldStream(
        enabled: false,
        mode: VoiceSessionMode.fullOnDevice,
      ),
      isFalse,
    );
  });

  test('options use the SDK payload names', () {
    final o = WhisperStreamSession.options(
      language: 'en',
      vadModelName: 'silero_vad',
      partialIntervalMs: 500,
      pausePartialMs: 200,
      minPartialSpeechMs: 300,
    );
    // Android refuses the stream without it; Apple ignores the key.
    expect(o['vad_model_name'], 'silero_vad');
    expect(o['partial_interval_ms'], 500);
    expect(o['pause_partial_ms'], 200);
    expect(o['min_partial_speech_ms'], 300);
    expect(o['language'], 'en');
  });

  test('audio queued before open is sent on the first pump, then only new '
      'audio', () async {
    final sdk = _FakeSdk();
    final s = sdk.session()..add([1, 2]);
    await s.pump();
    expect(sdk.appended, isEmpty, reason: 'not open yet');
    expect(s.pendingSamples, 2);
    s.open(const {});
    await s.pump();
    expect(s.pendingSamples, 0);
    s.add([3]);
    await s.pump();
    expect(sdk.appended, [
      [1.0, 2.0],
      [3.0],
    ]);
    expect(s.sentSamples, 3);
  });

  test(
    'no append before the native stream exists (unknown stream_id race)',
    () async {
      final sdk = _FakeSdk()..autoStart = false;
      final s = sdk.session()..add([1, 2]);
      s.open(const {});
      s.add([3]);
      await s.pump();
      await _flush();
      expect(sdk.appended, isEmpty, reason: 'native start not acknowledged');
      expect(s.pendingSamples, 3);

      sdk.startNative!();
      await _flush();
      expect(sdk.appended, [
        [1.0, 2.0, 3.0],
      ]);
      expect(s.failed, isFalse);
    },
  );

  test(
    'the name is written Noa in the live text and in the final text',
    () async {
      final sdk = _FakeSdk()..finalText = 'Hey Noah, where are you?';
      final s = sdk.session()..open(const {});
      s.add([1]);
      sdk.chunks.add({'kind': 'partial', 'delta': 'Hey Noah'});
      await _flush();
      expect(s.text, 'Hey Noa');
      final r = await s.finish(timeout: const Duration(seconds: 1));
      expect(r.text, 'Hey Noa, where are you?');
    },
  );

  test('finish waits for a late native start, then flushes', () async {
    final sdk = _FakeSdk()..autoStart = false;
    final s = sdk.session()..open(const {});
    s.add([1]);
    final result = s.finish(timeout: const Duration(seconds: 1));
    await _flush();
    expect(sdk.finishCalls, 0);
    sdk.startNative!();
    final r = await result;
    expect(r.failed, isFalse);
    expect(sdk.appendedBeforeFinish, 1);
    expect(r.text, 'hello world');
  });

  test('appends are serial and coalesce audio queued meanwhile', () async {
    final sdk = _FakeSdk();
    final s = sdk.session()..open(const {});
    sdk.appendGate = Completer<void>();
    s.add([1]);
    final first = s.pump();
    s.add([2]);
    s.add([3]);
    expect(identical(s.pump(), first), isTrue);
    sdk.appendGate!.complete();
    sdk.appendGate = null;
    await first;
    expect(sdk.appended, [
      [1.0],
      [2.0, 3.0],
    ]);
  });

  test('text is committed segments plus the live partial', () async {
    final sdk = _FakeSdk();
    final seen = <String>[];
    final s = sdk.session()..onText = seen.add;
    s.open(const {});
    sdk.chunks.add({'kind': 'committed', 'delta': ' Hi. '});
    sdk.chunks.add({'kind': 'partial', 'delta': 'there'});
    await _flush();
    expect(s.text, 'Hi. there');
    sdk.chunks.add({'kind': 'committed', 'delta': 'there friend'});
    await _flush();
    expect(s.text, 'Hi. there friend');
    expect(seen.last, 'Hi. there friend');
  });

  test('text covers the audio sent when its chunk arrived', () async {
    final sdk = _FakeSdk();
    final s = sdk.session()..add(List<double>.filled(1600, 0.1));
    s.open(const {});
    await s.pump();
    expect(s.coveredSamples, 0, reason: 'no text yet');
    sdk.chunks.add({'kind': 'partial', 'delta': 'fly to'});
    await _flush();
    expect(s.coveredSamples, 1600);
    // Audio sent after the partial is not covered until the next chunk.
    s.add(List<double>.filled(3200, 0.1));
    await s.pump();
    expect(s.sentSamples, 4800);
    expect(s.coveredSamples, 1600);
    sdk.chunks.add({'kind': 'committed', 'delta': 'fly to Paris'});
    await _flush();
    expect(s.coveredSamples, 4800);
  });

  test(
    'finish flushes the remainder first and returns the final text',
    () async {
      final sdk = _FakeSdk();
      final s = sdk.session()..open(const {});
      s.add([1, 2, 3]);
      final result = await s.finish(timeout: const Duration(seconds: 1));
      expect(result.failed, isFalse);
      expect(result.timedOut, isFalse);
      expect(result.text, 'hello world');
      expect(sdk.appendedBeforeFinish, 1);
      expect(sdk.cancelCalls, 0, reason: 'a finished stream is not cancelled');
    },
  );

  test('empty final text is null', () async {
    final sdk = _FakeSdk()..finalText = '  ';
    final s = sdk.session()..open(const {});
    final result = await s.finish(timeout: const Duration(seconds: 1));
    expect(result.failed, isFalse);
    expect(result.text, isNull);
  });

  test('finish timeout returns committed text and cancels natively', () async {
    final sdk = _FakeSdk()..emitFinal = false;
    final s = sdk.session()..open(const {});
    sdk.chunks.add({'kind': 'committed', 'delta': 'partial words'});
    await _flush();
    final result = await s.finish(timeout: const Duration(milliseconds: 50));
    expect(result.timedOut, isTrue);
    expect(result.failed, isFalse);
    expect(result.text, 'partial words');
    expect(sdk.cancelCalls, 1);
  });

  test('finish timeout keeps the live partial after committed text', () async {
    final sdk = _FakeSdk()..emitFinal = false;
    final s = sdk.session()..open(const {});
    sdk.chunks.add({'kind': 'committed', 'delta': 'tell me'});
    sdk.chunks.add({'kind': 'partial', 'delta': 'about the phone'});
    await _flush();
    final result = await s.finish(timeout: const Duration(milliseconds: 50));
    expect(result.timedOut, isTrue);
    expect(result.text, 'tell me about the phone');
  });

  test('finish timeout with no text returns null text', () async {
    final sdk = _FakeSdk()..emitFinal = false;
    final s = sdk.session()..open(const {});
    final result = await s.finish(timeout: const Duration(milliseconds: 50));
    expect(result.timedOut, isTrue);
    expect(result.failed, isFalse);
    expect(result.text, isNull);
  });

  test('a stream error fails the session so finish falls back', () async {
    final sdk = _FakeSdk();
    final s = sdk.session()..open(const {});
    sdk.chunks.addError(StateError('no vad add-on'));
    await _flush();
    expect(s.failed, isTrue);
    final result = await s.finish(timeout: const Duration(seconds: 1));
    expect(result.failed, isTrue);
    expect(result.text, isNull);
  });

  test('an append error fails the session', () async {
    final sdk = _FakeSdk()..appendError = StateError('append');
    final s = sdk.session()..open(const {});
    s.add([1]);
    await s.pump();
    expect(s.failed, isTrue);
    expect(s.isOpen, isFalse);
  });

  test('finish before open fails without a native cancel', () async {
    final sdk = _FakeSdk();
    final s = sdk.session()..add([1]);
    final result = await s.finish(timeout: const Duration(seconds: 1));
    expect(result.failed, isTrue);
    expect(sdk.cancelCalls, 0);
  });

  test(
    'cancel tears the native stream down once and drops new audio',
    () async {
      final sdk = _FakeSdk();
      final s = sdk.session()..open(const {});
      s.cancel();
      s.cancel();
      s.add([1]);
      await s.pump();
      await _flush();
      expect(sdk.cancelCalls, 1);
      expect(sdk.appended, isEmpty);
    },
  );
}
