import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/ai_models/models/model_status.dart';
import 'package:noa/features/library/widgets/captured_speech_nlp_switch.dart';
import 'package:noa/services/voice/notes/captured_speech_nlp_mode.dart';

String _text({
  CapturedSpeechNlpMode mode = CapturedSpeechNlpMode.immediate,
  bool english = true,
  bool onDeviceSpeech = true,
  ModelStatus? model,
  int tagged = 0,
  int untagged = 0,
  int held = 0,
}) {
  return glinerelStatusText(
    mode: mode,
    english: english,
    onDeviceSpeech: onDeviceSpeech,
    model: model,
    tagged: tagged,
    untagged: untagged,
    held: held,
  );
}

void main() {
  test('off says notes are text only, nothing else', () {
    final text = _text(mode: CapturedSpeechNlpMode.off);
    expect(text, contains('Off — note lines are sent as text only'));
    expect(text, isNot(contains('Model:')));
  });

  test('not English or not on-device: server path, no model line', () {
    expect(_text(english: false), contains('not English'));
    expect(_text(english: false), isNot(contains('Model:')));
    expect(_text(onDeviceSpeech: false), contains('full on-device speech'));
  });

  test('model state and counts', () {
    final ready = _text(
      model: const ModelStatus(phase: ModelPhase.ready),
      tagged: 5,
      untagged: 2,
    );
    expect(ready, contains('Model: ready'));
    expect(ready, contains('5 tagged · 2 without'));
    expect(ready, isNot(contains('waiting')));
    expect(
      _text(model: const ModelStatus(phase: ModelPhase.loading)),
      contains('downloading / starting'),
    );
    expect(_text(), contains('loads with the voice models'));
  });

  test('later shows lines waiting on disk', () {
    final text = _text(mode: CapturedSpeechNlpMode.later, held: 3);
    expect(text, contains('Later (default)'));
    expect(text, contains('3 waiting'));
  });

  test('mode tokens round-trip; unknown is off', () {
    for (final mode in CapturedSpeechNlpMode.values) {
      expect(CapturedSpeechNlpMode.fromToken(mode.token), mode);
    }
    expect(CapturedSpeechNlpMode.fromToken(null), CapturedSpeechNlpMode.off);
    expect(CapturedSpeechNlpMode.fromToken('x'), CapturedSpeechNlpMode.off);
  });
}
