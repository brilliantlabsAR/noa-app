import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/low_power_voice_hold.dart';

void main() {
  tearDown(() => LowPowerVoiceHold.ask = null);

  test('no prompt set up: a session start goes straight on', () async {
    await LowPowerVoiceHold.beforeVoiceStart();
  });

  test('a session start waits for the answer', () async {
    var answered = false;
    LowPowerVoiceHold.ask = () async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      answered = true;
    };
    await LowPowerVoiceHold.beforeVoiceStart();
    expect(answered, isTrue);
  });

  test('a failing prompt never stops the session', () async {
    LowPowerVoiceHold.ask = () async => throw StateError('no screen');
    await LowPowerVoiceHold.beforeVoiceStart();
  });

  test('trying to start again while waiting signals the prompt', () async {
    var nudged = 0;
    final sub = LowPowerVoiceHold.nudges.listen((_) => nudged++);
    LowPowerVoiceHold.nudge();
    await Future<void>.delayed(Duration.zero);
    expect(nudged, 1);
    await sub.cancel();
  });
}
