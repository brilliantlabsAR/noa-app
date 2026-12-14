import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';

const _talk = NpcTalk(
  speaker: NpcTalkSpeaker(name: 'Ember'),
  message: 'Hi',
  speaks: false,
);

void main() {
  test('open shows the talk and re-types on each open; dismiss clears', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(npcTalkProvider.notifier);

    notifier.open(_talk);
    expect(container.read(npcTalkProvider).isActive, isTrue);
    expect(container.read(npcTalkProvider).tick, 1);

    notifier.open(_talk);
    expect(container.read(npcTalkProvider).tick, 2);

    notifier.dismiss();
    expect(container.read(npcTalkProvider).isActive, isFalse);
    expect(container.read(npcTalkProvider).speaking, isFalse);
  });

  test('spoken text is the message then each point', () {
    const talk = NpcTalk(
      speaker: NpcTalkSpeaker(name: 'Noa'),
      message: 'Here is what they said.',
      points: ['One', 'Two'],
    );
    expect(talk.spokenText, 'Here is what they said.\nOne\nTwo');
  });
}
