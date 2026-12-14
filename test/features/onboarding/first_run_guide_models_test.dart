import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';

void main() {
  group('FirstRunGuideStep', () {
    test('hatch waits for both lessons, then may run', () {
      expect(FirstRunGuideStep.none.allowsHatch, isFalse);
      expect(FirstRunGuideStep.talkToNoa.allowsHatch, isFalse);
      expect(FirstRunGuideStep.voiceNote.allowsHatch, isFalse);
      expect(FirstRunGuideStep.awaitHatch.allowsHatch, isTrue);
      expect(FirstRunGuideStep.meetNpc.allowsHatch, isTrue);
      expect(FirstRunGuideStep.done.allowsHatch, isTrue);
    });

    test('unknown or missing stored name falls back to none', () {
      expect(FirstRunGuideStep.fromName(null), FirstRunGuideStep.none);
      expect(FirstRunGuideStep.fromName('bogus'), FirstRunGuideStep.none);
      expect(FirstRunGuideStep.fromName('meetNpc'), FirstRunGuideStep.meetNpc);
      expect(
        FirstRunGuideStep.fromName('miniApps'),
        FirstRunGuideStep.miniApps,
      );
    });

    test('MiniApps step comes after the hatch and can be skipped', () {
      expect(FirstRunGuideStep.miniApps.allowsHatch, isTrue);
      expect(FirstRunGuideStep.miniApps.offersNextAfterDwell, isTrue);
      expect(FirstRunGuideStep.miniApps.waitsOnHatch, isFalse);
      expect(FirstRunGuideStep.miniApps.awaitsNpcTalk, isFalse);
      expect(FirstRunGuideStep.meetNpc.offersNextAfterDwell, isFalse);
    });

    test('new steps are appended so saved steps keep their meaning', () {
      expect(FirstRunGuideStep.values.last, FirstRunGuideStep.miniApps);
      expect(
        FirstRunGuideStep.values.indexOf(FirstRunGuideStep.meetNpcLater),
        6,
      );
    });
  });

  group('firstRunGuideMessage', () {
    String? message(
      FirstRunGuideStep step, {
      bool phoneMode = false,
      bool noteActive = false,
      bool hatchSlow = false,
      bool hatchFailed = false,
      bool talkEndHint = false,
    }) {
      return firstRunGuideMessage(
        step: step,
        phoneMode: phoneMode,
        noteActive: noteActive,
        hatchSlow: hatchSlow,
        hatchFailed: hatchFailed,
        talkEndHint: talkEndHint,
      );
    }

    test('talk end hint says how to end the chat per device', () {
      final halo = message(FirstRunGuideStep.talkToNoa, talkEndHint: true)!;
      expect(halo, contains('stay quiet'));
      expect(halo, contains('■'));
      expect(halo, contains("Halo's button"));
      expect(halo, contains('Next'));
      final phone = message(
        FirstRunGuideStep.talkToNoa,
        phoneMode: true,
        talkEndHint: true,
      )!;
      expect(phone, contains('stay quiet'));
      expect(phone, isNot(contains('Halo')));
    });

    test('no bubble before the guide starts or after it ends', () {
      expect(message(FirstRunGuideStep.none), isNull);
      expect(message(FirstRunGuideStep.done), isNull);
    });

    test('talk lesson names the Halo wake word only on Halo', () {
      expect(message(FirstRunGuideStep.talkToNoa)!, contains('Hey Noa'));
      expect(
        message(FirstRunGuideStep.talkToNoa, phoneMode: true)!,
        isNot(contains('Hey Noa')),
      );
    });

    test('closing map card covers 👥 People (no characters), wake word on Halo only', () {
      final halo = message(FirstRunGuideStep.meetNpc)!;
      expect(halo, contains('all set'));
      expect(halo, isNot(contains('Characters')));
      expect(halo, contains('👥 People'));
      expect(halo, contains('Hey Noa'));
      final phone = message(FirstRunGuideStep.meetNpc, phoneMode: true)!;
      expect(phone, contains('all set'));
      expect(phone, contains('👥 People'));
      expect(phone, isNot(contains('Hey Noa')));
    });

    test('MiniApps step points at 🛠️ and the way back', () {
      final text = message(FirstRunGuideStep.miniApps)!;
      expect(text, contains('🛠️'));
      expect(text, contains('🏠'));
      expect(text, contains('MiniApps'));
    });

    test('voice note lesson teaches the right button per mode', () {
      expect(message(FirstRunGuideStep.voiceNote)!, contains('Halo'));
      expect(message(FirstRunGuideStep.voiceNote)!, contains('⏺️'));
      expect(
        message(FirstRunGuideStep.voiceNote, phoneMode: true)!,
        contains('⏺️'),
      );
      expect(
        message(
          FirstRunGuideStep.voiceNote,
          phoneMode: true,
          noteActive: true,
        )!,
        contains('⏹️'),
      );
      expect(
        message(FirstRunGuideStep.voiceNote, noteActive: true)!,
        contains('Capturing for memory'),
      );
    });

    test('a failed hatch replaces every hatch-wait bubble', () {
      for (final step in [
        FirstRunGuideStep.talkToNoa,
        FirstRunGuideStep.voiceNote,
        FirstRunGuideStep.awaitHatch,
      ]) {
        expect(
          message(step, hatchFailed: true),
          contains("didn't finish hatching"),
        );
      }
      // After naming the flag no longer matters.
      expect(
        message(FirstRunGuideStep.meetNpc, hatchFailed: true),
        message(FirstRunGuideStep.meetNpc),
      );
    });

    test('talk lesson after naming drops the "while we wait" line', () {
      for (final phone in [true, false]) {
        final before = firstRunGuideMessage(
          step: FirstRunGuideStep.talkToNoa,
          phoneMode: phone,
          noteActive: false,
          hatchSlow: false,
        )!;
        final after = firstRunGuideMessage(
          step: FirstRunGuideStep.talkToNoa,
          phoneMode: phone,
          noteActive: false,
          hatchSlow: false,
          afterHatch: true,
        )!;
        expect(before, contains('hatching'));
        expect(after, isNot(contains('hatching')));
        expect(after, contains('say hi'));
      }
    });

    test('talk lesson says voice is getting ready until it is live', () {
      final waiting = firstRunGuideMessage(
        step: FirstRunGuideStep.talkToNoa,
        phoneMode: false,
        noteActive: false,
        hatchSlow: false,
        voiceReady: false,
      )!;
      expect(waiting, contains('getting my voice ready'));
      // Typing waits for the same session as voice: never offered here.
      expect(waiting, isNot(contains('type')));
      // Other steps ignore it.
      expect(
        firstRunGuideMessage(
          step: FirstRunGuideStep.voiceNote,
          phoneMode: false,
          noteActive: false,
          hatchSlow: false,
          voiceReady: false,
        ),
        firstRunGuideMessage(
          step: FirstRunGuideStep.voiceNote,
          phoneMode: false,
          noteActive: false,
          hatchSlow: false,
        ),
      );
    });

    test('talk lesson waits on loading models and points to Settings', () {
      final loading = firstRunGuideMessage(
        step: FirstRunGuideStep.talkToNoa,
        phoneMode: false,
        noteActive: false,
        hatchSlow: false,
        afterHatch: true,
        voiceReady: false,
        modelsLoading: true,
      )!;
      expect(loading, contains('loading my AI models'));
      expect(loading, contains('Open Settings'));
      // The end-of-chat hint still wins mid-conversation.
      final hint = firstRunGuideMessage(
        step: FirstRunGuideStep.talkToNoa,
        phoneMode: false,
        noteActive: false,
        hatchSlow: false,
        talkEndHint: true,
        modelsLoading: true,
      )!;
      expect(hint, contains('stay quiet'));
    });

    test('hatch wait says so when the hatch is slow', () {
      expect(
        message(FirstRunGuideStep.awaitHatch, hatchSlow: true),
        isNot(message(FirstRunGuideStep.awaitHatch)),
      );
    });
  });
}
