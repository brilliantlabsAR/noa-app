import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/embryo/hatching_state_provider.dart';

void main() {
  test('locksHeroLayout covers waiting, blast, and reveal', () {
    expect(HatchingPhase.idle.locksHeroLayout, isFalse);
    expect(HatchingPhase.waitingForAvatar.locksHeroLayout, isTrue);
    expect(HatchingPhase.blasting.locksHeroLayout, isTrue);
    expect(HatchingPhase.revealingAvatar.locksHeroLayout, isTrue);
  });

  test('showsHatchedAvatarUnderBlast is blast and reveal only', () {
    expect(
      HatchingPhase.waitingForAvatar.showsHatchedAvatarUnderBlast,
      isFalse,
    );
    expect(HatchingPhase.blasting.showsHatchedAvatarUnderBlast, isTrue);
    expect(HatchingPhase.revealingAvatar.showsHatchedAvatarUnderBlast, isTrue);
  });

  group('heroOwnsSelfDuringHatch', () {
    bool owns({
      bool questionnaire = false,
      bool revealPending = false,
      String? meetPrompt,
      HatchingPhase phase = HatchingPhase.idle,
    }) => heroOwnsSelfDuringHatch(
      showingQuestionnaire: questionnaire,
      genesisHatchRevealPending: revealPending,
      genesisHatchMeetPrompt: meetPrompt,
      hatchingPhase: phase,
    );

    test('naming prompt, reveal, meet prompt and hatch phases own self', () {
      expect(owns(questionnaire: true), isTrue);
      expect(owns(revealPending: true), isTrue);
      expect(owns(meetPrompt: 'Meet your avatar'), isTrue);
      expect(owns(phase: HatchingPhase.waitingForAvatar), isTrue);
      expect(owns(phase: HatchingPhase.blasting), isTrue);
      expect(owns(phase: HatchingPhase.revealingAvatar), isTrue);
    });

    test('after the ceremony the native self pin takes over', () {
      expect(owns(), isFalse);
    });
  });
}
