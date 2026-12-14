import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/game/providers/pvp_relations_provider.dart';
import 'package:noa/models/game/pvp_relation.dart';

void main() {
  late ProviderContainer container;
  setUp(() {
    container = ProviderContainer();
    pvpRelationsLastLiveWriteAt = DateTime.fromMillisecondsSinceEpoch(0);
  });
  tearDown(() => container.dispose());

  PvpRelation rel(PvpRelationState state, {String id = 'c1'}) =>
      PvpRelation(opponentId: 'u2', state: state, challengeId: id);

  test('a read started before a live write is dropped', () {
    final controller = container.read(pvpRelationsProvider.notifier);
    final readStartedAt = DateTime.now();
    applyPvpRelation(controller, rel(PvpRelationState.waiting));
    applyPvpRelation(
      controller,
      rel(PvpRelationState.yourTurn),
      readStartedAt: readStartedAt.subtract(const Duration(seconds: 1)),
    );
    expect(controller.state['u2']?.state, PvpRelationState.waiting);
  });

  test('a read does not count as a live write', () {
    final controller = container.read(pvpRelationsProvider.notifier);
    final before = pvpRelationsLastLiveWriteAt;
    applyPvpRelation(
      controller,
      rel(PvpRelationState.yourTurn),
      readStartedAt: DateTime.now(),
    );
    expect(controller.state['u2']?.state, PvpRelationState.yourTurn);
    expect(pvpRelationsLastLiveWriteAt, before);
  });

  test('an identical relation is not rewritten', () {
    final controller = container.read(pvpRelationsProvider.notifier);
    applyPvpRelation(controller, rel(PvpRelationState.yourTurn));
    final first = controller.state;
    applyPvpRelation(controller, rel(PvpRelationState.yourTurn));
    expect(identical(controller.state, first), isTrue);
  });

  test('a late turn event cannot reopen an ended match', () {
    final controller = container.read(pvpRelationsProvider.notifier);
    applyPvpRelation(controller, rel(PvpRelationState.resultUnseen));
    applyPvpRelation(controller, rel(PvpRelationState.yourTurn));
    expect(controller.state['u2']?.state, PvpRelationState.resultUnseen);
    // A new match (other challenge id) still goes through.
    applyPvpRelation(
      controller,
      rel(PvpRelationState.challengeReceived, id: 'c2'),
    );
    expect(controller.state['u2']?.state, PvpRelationState.challengeReceived);
  });
}
