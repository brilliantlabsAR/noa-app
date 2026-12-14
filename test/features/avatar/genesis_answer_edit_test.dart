import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/avatar/genesis/providers/genesis_answer_edit_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/services/genesis/genesis_service.dart';

const _answers = [
  {
    'onboarding_step': 1,
    'onboarding_step_name': 'The Form',
    'scenario_text': 'What is it?',
    'user_response': 'A yellow mouse',
  },
  {
    'onboarding_step': 2,
    'onboarding_step_name': 'The Look',
    'scenario_text': 'How does it look?',
    'user_response': 'Red cheeks',
  },
  {
    'onboarding_step': 3,
    'onboarding_step_name': 'The Vibe',
    'scenario_text': 'Its vibe?',
    'user_response': 'Calm',
  },
];

class _FakeGenesis extends GenesisService {
  _FakeGenesis(super.ref);

  final calls = <(int, String?)>[];
  var hatches = 0;
  String state = 'ready_to_hatch';
  bool failNext = false;

  @override
  Future<GenesisV3InteractResponse> interact({
    required int onboardingStep,
    String? userResponse,
    int? inAppNotificationId,
  }) async {
    calls.add((onboardingStep, userResponse));
    if (failNext) {
      failNext = false;
      throw StateError('409');
    }
    return GenesisV3InteractResponse.fromFcmMap({
      'state': state,
      'next_onboarding_step': 4,
      'system_response': onboardingStep == 0 ? null : 'Ooh, new!',
      if (onboardingStep == 0) 'answers': jsonEncode(_answers),
    }, submittedStep: onboardingStep);
  }

  @override
  Future<void> retryHatch({int? inAppNotificationId}) async {
    hatches++;
  }
}

void main() {
  group('parsing', () {
    test('answers from a push (JSON string) and a socket (list)', () {
      final fromPush = GenesisAnswer.listFrom(jsonEncode(_answers));
      final fromWs = GenesisAnswer.listFrom(_answers.reversed.toList());
      expect(fromPush.map((a) => a.step), [1, 2, 3]);
      expect(fromWs.map((a) => a.step), [1, 2, 3]);
      expect(fromPush.first.stepName, 'The Form');
      expect(fromPush.first.question, 'What is it?');
      expect(fromPush.first.answer, 'A yellow mouse');
    });

    test('missing or broken answers: empty, never a throw', () {
      expect(GenesisAnswer.listFrom(null), isEmpty);
      expect(GenesisAnswer.listFrom(''), isEmpty);
      expect(GenesisAnswer.listFrom('not json'), isEmpty);
      expect(
        GenesisAnswer.listFrom([
          {'onboarding_step': 9},
          'x',
        ]),
        isEmpty,
      );
    });

    test('refusal only for reason character_refused', () {
      expect(
        GenesisHatchRefusal.fromPush({'type': 'genesis_hatch_failed'}),
        isNull,
      );
      final r = GenesisHatchRefusal.fromPush({
        'reason': 'character_refused',
        'edit_onboarding_steps': '[1, 2]',
      }, body: 'Too like a known character.');
      expect(r!.message, 'Too like a known character.');
      expect(r.editSteps, [1, 2]);
    });

    test('refusal without steps or body: form and look, default text', () {
      final r = GenesisHatchRefusal.fromPush({'reason': 'character_refused'});
      expect(r!.editSteps, GenesisHatchRefusal.defaultEditSteps);
      expect(r.message, contains('known character'));
    });
  });

  group('edit flow', () {
    late ProviderContainer container;
    late _FakeGenesis genesis;
    var started = 0;

    setUp(() {
      started = 0;
      container = ProviderContainer(
        overrides: [
          genesisServiceProvider.overrideWith((ref) {
            genesis = _FakeGenesis(ref);
            return genesis;
          }),
        ],
      );
      // Built eagerly so the fake is the one the editor reads.
      container.read(genesisServiceProvider);
    });
    tearDown(() => container.dispose());

    NpcTalk? talk() => container.read(npcTalkProvider).talk;

    Future<void> start() => container
        .read(genesisAnswerEditProvider.notifier)
        .start(editSteps: [1, 2], onHatchStarted: () => started++);

    test('asks form then look with the old answer in the box', () async {
      await start();
      expect(container.read(genesisAnswerEditProvider), isTrue);
      expect(genesis.calls.single, (0, null));
      expect(talk()!.message, 'What is it?');
      expect(talk()!.reply!.initialText, 'A yellow mouse');
      expect(talk()!.header, 'The Form · 1 of 2');
    });

    test('kept answer is not sent; changed one is; then the hatch', () async {
      await start();
      expect(await talk()!.reply!.onSend('A yellow mouse'), isTrue);
      expect(genesis.calls, hasLength(1));
      expect(talk()!.message, 'How does it look?');

      expect(await talk()!.reply!.onSend('Blue fur, star ears'), isTrue);
      expect(genesis.calls.last, (2, 'Blue fur, star ears'));
      await pumpEventQueue();
      expect(genesis.hatches, 1);
      expect(started, 1);
      expect(container.read(genesisAnswerEditProvider), isFalse);
      expect(talk(), isNull);
    });

    test('the narrator reacts to a change before the next question', () async {
      await start();
      await talk()!.reply!.onSend('A green lizard');
      expect(talk()!.message, 'Ooh, new!\n\nHow does it look?');
    });

    test('a failed save keeps the question with an error', () async {
      await start();
      genesis.failNext = true;
      expect(await talk()!.reply!.onSend('Something else'), isFalse);
      expect(talk()!.message, 'What is it?');
      expect(talk()!.reply!.error, isNotNull);
      expect(container.read(genesisAnswerEditProvider), isTrue);
    });

    test('X stops: no hatch, editing over', () async {
      await start();
      container.read(npcTalkProvider.notifier).closeByPlayer();
      expect(container.read(genesisAnswerEditProvider), isFalse);
      expect(genesis.hatches, 0);
      expect(started, 0);
    });

    test('another talk taking the overlay ends the edit', () async {
      await start();
      container
          .read(npcTalkProvider.notifier)
          .open(
            const NpcTalk(
              id: 'shadow-1',
              speaker: NpcTalkSpeaker(name: 'Shadow'),
              message: 'Hello',
              speaks: false,
            ),
          );
      expect(container.read(genesisAnswerEditProvider), isFalse);
      // And "Change answers" works again.
      await start();
      expect(container.read(genesisAnswerEditProvider), isTrue);
    });

    test('every answer kept: asks before hatching the same ones', () async {
      await start();
      await talk()!.reply!.onSend('A yellow mouse');
      await talk()!.reply!.onSend('Red cheeks');
      expect(genesis.hatches, 0);
      expect(talk()!.message, contains('same answers'));
      final labels = talk()!.actions.map((a) => a.label).toList();
      expect(labels, ['Change them', 'Hatch anyway']);
      // Change them: back to the first question.
      talk()!.actions.first.onTap!();
      expect(talk()!.message, 'What is it?');
    });

    test(
      'hatch anyway, then X while it posts: still back to waiting',
      () async {
        await start();
        await talk()!.reply!.onSend('A yellow mouse');
        await talk()!.reply!.onSend('Red cheeks');
        talk()!.actions.last.onTap!();
        container.read(npcTalkProvider.notifier).closeByPlayer();
        await pumpEventQueue();
        expect(genesis.hatches, 1);
        expect(started, 1);
      },
    );

    test('already hatched meanwhile: nothing to edit, closes', () async {
      genesis.state = 'hatched';
      await start();
      expect(container.read(genesisAnswerEditProvider), isFalse);
      expect(talk(), isNull);
      expect(genesis.hatches, 0);
    });
  });
}
