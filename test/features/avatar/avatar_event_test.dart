import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/evolution/models/evolution_avatar_event.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';

const _evolutionReady = AvatarEvent(
  kind: AvatarEventKind.evolution,
  calloutLabel: 'Hey, lets \ntalk',
  title: 'EVOLUTION',
  subtitle: 'Your avatar wants to talk.',
  needsPlayer: true,
);

const _evolving = AvatarEvent(
  kind: AvatarEventKind.evolution,
  calloutLabel: 'Evolving…',
  title: 'EVOLUTION',
  subtitle: 'Evolving…',
  needsPlayer: false,
);

const _pvpTurn = AvatarEvent(
  kind: AvatarEventKind.pvp,
  calloutLabel: 'Your turn',
  title: 'SARA',
  subtitle: 'Your turn against @sara.',
  needsPlayer: true,
);

const _pvpWaiting = AvatarEvent(
  kind: AvatarEventKind.pvp,
  calloutLabel: 'Their turn',
  title: 'SARA',
  subtitle: 'Waiting for @sara.',
  needsPlayer: false,
);

void main() {
  group('avatarCalloutFor', () {
    test('no events → no callout', () {
      expect(avatarCalloutFor(const []), isNull);
    });

    test('one event → its own text, opens directly', () {
      final callout = avatarCalloutFor(const [_pvpTurn])!;
      expect(callout.isPicker, isFalse);
      expect(callout.event, _pvpTurn);
    });

    test('two events need the player → the player chooses', () {
      final callout = avatarCalloutFor(const [_evolutionReady, _pvpTurn])!;
      expect(callout.isPicker, isTrue);
      expect(callout.choices, const [_evolutionReady, _pvpTurn]);
    });

    test('a status that only waits does not make a picker: the event that '
        'needs the player owns the callout', () {
      final callout = avatarCalloutFor(const [_evolving, _pvpTurn])!;
      expect(callout.isPicker, isFalse);
      expect(callout.event, _pvpTurn);
    });

    test('only waiting statuses → the first one, still one callout', () {
      final callout = avatarCalloutFor(const [_evolving, _pvpWaiting])!;
      expect(callout.isPicker, isFalse);
      expect(callout.event, _evolving);
    });
  });

  group('evolutionAvatarEvent', () {
    test('no badge → no event', () {
      expect(evolutionAvatarEvent(const EvolutionState()), isNull);
      expect(
        evolutionAvatarEvent(
          const EvolutionState(
            phase: EvolutionPhase.ready,
            conversationOpen: true,
          ),
        ),
        isNull,
      );
    });

    test('a waiting question needs the player', () {
      expect(
        evolutionAvatarEvent(const EvolutionState(phase: EvolutionPhase.ready)),
        _evolutionReady,
      );
    });

    test('a failure keeps its own callout text', () {
      final event = evolutionAvatarEvent(
        const EvolutionState(phase: EvolutionPhase.ready, failureNotice: 'x'),
      )!;
      expect(event.calloutLabel, 'Evolution\nfailed');
      expect(event.needsPlayer, isTrue);
    });

    test('"Evolving…" only waits; stale asks for a tap', () {
      expect(
        evolutionAvatarEvent(
          const EvolutionState(phase: EvolutionPhase.submitted),
        ),
        _evolving,
      );
      final stale = evolutionAvatarEvent(
        const EvolutionState(
          phase: EvolutionPhase.submitted,
          submittedStale: true,
        ),
      )!;
      expect(stale.calloutLabel, 'Still evolving…\ntap to check');
      expect(stale.needsPlayer, isFalse);
    });

    test('a finished evolution is blue and needs the player', () {
      final event = evolutionAvatarEvent(
        const EvolutionState(phase: EvolutionPhase.complete),
      )!;
      expect(event.calloutLabel, 'Evolved!');
      expect(event.isBlue, isTrue);
      expect(event.needsPlayer, isTrue);
    });
  });
}
