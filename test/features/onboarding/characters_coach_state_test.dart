import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/providers/characters_coach_provider.dart';

void main() {
  group('CharactersCoachState', () {
    test('wanted only once loaded for a user and not seen yet', () {
      expect(const CharactersCoachState().wanted, isFalse);
      expect(const CharactersCoachState(hydrated: true).wanted, isTrue);
      expect(
        const CharactersCoachState(hydrated: true, seen: true).wanted,
        isFalse,
      );
    });

    test('"+" coach comes first, only inside the Characters window', () {
      const fresh = CharactersCoachState(hydrated: true);
      expect(fresh.wantsPlay, isTrue);
      final playDone = fresh.copyWith(playSeen: true);
      expect(playDone.wantsPlay, isFalse);
      expect(playDone.wanted, isTrue, reason: 'window closes when marked seen');
      // Accounts that already finished Characters never get the "+" coach.
      expect(
        const CharactersCoachState(hydrated: true, seen: true).wantsPlay,
        isFalse,
      );
      expect(const CharactersCoachState().wantsPlay, isFalse);
    });
  });
}
