import 'package:flutter_test/flutter_test.dart';
import 'package:noa/services/voice/low_power_voice_hint.dart';

void main() {
  late DateTime now;
  late LowPowerVoicePrompt prompt;

  setUp(() {
    now = DateTime(2026, 11, 18, 12);
    prompt = LowPowerVoicePrompt(clock: () => now);
  });

  bool ask({
    bool? lowPower = true,
    bool onDeviceVoice = true,
    bool foreground = true,
    bool appReady = true,
    bool conversing = false,
  }) => prompt.shouldAsk(
    lowPower: lowPower,
    onDeviceVoice: onDeviceVoice,
    foreground: foreground,
    appReady: appReady,
    conversing: conversing,
    modeName: 'fullOnDevice',
  );

  test('on-device voice with power saving on: asks before any talking', () {
    expect(ask(), isTrue);
  });

  test('power saving off or not known yet: never asks', () {
    expect(ask(lowPower: false), isFalse);
    expect(ask(lowPower: null), isFalse);
  });

  test('hybrid / realtime voice (cloud speech): never asks', () {
    expect(ask(onDeviceVoice: false), isFalse);
  });

  test('waits while setup, the tour or another overlay is up', () {
    expect(ask(appReady: false), isFalse);
    expect(ask(appReady: true), isTrue);
  });

  test('waits while the app is in the background', () {
    expect(ask(foreground: false), isFalse);
    expect(ask(foreground: true), isTrue);
  });

  test('never interrupts a conversation: asks once it ends', () {
    expect(ask(conversing: true), isFalse);
    expect(ask(conversing: false), isTrue);
  });

  test('once per stretch of power saving', () {
    expect(ask(), isTrue);
    expect(ask(), isFalse);
    expect(ask(), isFalse);
  });

  test('turned off then on again: a new stretch, asks again', () {
    expect(ask(), isTrue);
    expect(ask(lowPower: false), isFalse);
    expect(ask(lowPower: true), isTrue);
  });

  test('"Keep going" stays quiet for 12 hours, even on a new stretch', () {
    expect(ask(), isTrue);
    prompt.keepGoing();
    ask(lowPower: false);
    now = now.add(const Duration(hours: 2));
    expect(ask(), isFalse);
    now = now.add(const Duration(hours: 11));
    expect(ask(), isTrue);
  });

  test('"Keep going" saved from an earlier launch is respected', () {
    prompt = LowPowerVoicePrompt(
      clock: () => now,
      keptGoingAt: now.subtract(const Duration(hours: 1)),
    );
    expect(ask(), isFalse);
  });

  test('could not open (no screen yet): asks again next time', () {
    expect(ask(), isTrue);
    prompt.cancelAsk();
    expect(ask(), isTrue);
  });
}
