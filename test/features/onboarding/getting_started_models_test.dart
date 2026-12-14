import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/onboarding/models/getting_started_models.dart';

void main() {
  group('GettingStartedItem', () {
    test('stored names round-trip; unknown names are dropped', () {
      for (final item in GettingStartedItem.values) {
        expect(GettingStartedItem.fromName(item.name), item);
      }
      expect(GettingStartedItem.fromName('bogus'), isNull);
      expect(GettingStartedItem.fromName(''), isNull);
    });

    test('every row says which pillar it belongs to', () {
      expect(GettingStartedItem.talkToNoa.pillar, 'ASK');
      expect(GettingStartedItem.makeMiniApp.pillar, 'MAKE');
      expect(GettingStartedItem.battleFriend.pillar, 'PLAY');
      expect(GettingStartedItem.startStory.pillar, 'PLAY');
    });

    test('the sheet shows every row but the retired ones, once', () {
      final shown = GettingStartedItem.values.toSet()
        ..remove(GettingStartedItem.startStory)
        ..remove(GettingStartedItem.meetCharacter);
      expect(GettingStartedItem.displayOrder.toSet(), shown);
      expect(GettingStartedItem.displayOrder.length, shown.length);
    });

    test('old story / character ticks neither count nor finish the list', () {
      final state = GettingStartedState(
        eligible: true,
        done: {
          ...GettingStartedItem.displayOrder.take(2),
          GettingStartedItem.startStory,
          GettingStartedItem.meetCharacter,
        },
      );
      expect(state.doneCount, 2);
      expect(state.showOnHome, isTrue);
    });

    test('map and stats rows carry a one-time tip; others do not', () {
      expect(GettingStartedItem.exploreWorld.firstUseTip, isNotNull);
      expect(GettingStartedItem.checkStats.firstUseTip, isNotNull);
      expect(GettingStartedItem.talkToNoa.firstUseTip, isNull);
    });

    test('copy avoids gamer words', () {
      for (final item in GettingStartedItem.values) {
        final text = '${item.title} ${item.hint}';
        expect(text, isNot(contains('NPC')));
        expect(text, isNot(contains('PvP')));
      }
    });
  });

  group('GettingStartedState.showOnHome', () {
    test('hidden for accounts that are not on the short first run', () {
      expect(const GettingStartedState().showOnHome, isFalse);
    });

    test('shows while something is left', () {
      const state = GettingStartedState(
        eligible: true,
        done: {GettingStartedItem.talkToNoa, GettingStartedItem.hatchAvatar},
      );
      expect(state.showOnHome, isTrue);
      expect(state.doneCount, 2);
      expect(state.total, GettingStartedItem.displayOrder.length);
    });

    test('hidden once dismissed', () {
      const state = GettingStartedState(eligible: true, dismissed: true);
      expect(state.showOnHome, isFalse);
    });

    test('hidden once everything is done', () {
      final state = GettingStartedState(
        eligible: true,
        done: GettingStartedItem.values.toSet(),
      );
      expect(state.allDone, isTrue);
      expect(state.showOnHome, isFalse);
    });
  });
}
