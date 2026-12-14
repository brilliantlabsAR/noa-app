import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/overlay_coordinator.dart';
import 'package:noa/services/overlay_gate.dart';

/// Fakes expose the one field the coordinator watches and record closes.
class _FakeEncounter extends EncounterController {
  int exits = 0;
  int declines = 0;

  @override
  EncounterState build() => EncounterState();

  void setStatus(EncounterStatus status) {
    state = state.copyWith(status: status);
  }

  @override
  void exitEncounter() {
    exits++;
    setStatus(EncounterStatus.idle);
  }

  @override
  void declineEncounter() {
    declines++;
    setStatus(EncounterStatus.idle);
  }
}

class _FakeChatOverlay extends ChatOverlayNotifier {
  int collapses = 0;

  @override
  ChatOverlayData build() => const ChatOverlayData();

  void showGenesis({bool pendingCheck = false}) {
    state = state.copyWith(
      showingQuestionnaire: true,
      pendingGenesisCheck: pendingCheck,
    );
  }

  @override
  void collapseOverlay() {
    collapses++;
    state = state.copyWith(showingQuestionnaire: false);
  }
}

class _FakeWizard extends ChallengeWizardNotifier {
  @override
  ChallengeWizardState build() => const ChallengeWizardState();

  @override
  void dismiss() {
    state = const ChallengeWizardState();
  }
}

class _FakeEvolution extends EvolutionNotifier {
  int dismisses = 0;

  @override
  EvolutionState build() => const EvolutionState();

  void open({EvolutionPhase phase = EvolutionPhase.ready}) {
    state = EvolutionState(conversationOpen: true, phase: phase);
  }

  @override
  void dismiss() {
    dismisses++;
    state = const EvolutionState();
  }
}

class _FakeProgram extends SimpleExecutionStateNotifier {
  @override
  SimpleExecutionStateData build() =>
      const SimpleExecutionStateData(state: SimpleExecutionState.idle);
}

class _Harness {
  _Harness()
    : encounter = _FakeEncounter(),
      chat = _FakeChatOverlay(),
      evolution = _FakeEvolution() {
    container = ProviderContainer(
      overrides: [
        encounterControllerProvider.overrideWith(() => encounter),
        chatOverlayNotifierProvider.overrideWith(() => chat),
        challengeWizardProvider.overrideWith(_FakeWizard.new),
        evolutionNotifierProvider.overrideWith(() => evolution),
        simpleExecutionStateNotifierProvider.overrideWith(_FakeProgram.new),
      ],
    );
    addTearDown(container.dispose);
    // keepAlive notifier: touch it so its listener on the kind is live.
    container.read(overlayCoordinatorProvider);
  }

  final _FakeEncounter encounter;
  final _FakeChatOverlay chat;
  final _FakeEvolution evolution;
  late final ProviderContainer container;

  OverlayCoordinator get coordinator =>
      container.read(overlayCoordinatorProvider.notifier);
  OverlayCoordinatorState get state =>
      container.read(overlayCoordinatorProvider);
  ActiveOverlayKind get kind => container.read(activeOverlayKindProvider);

  /// An evolution request whose `open` flips the fake evolution on and
  /// counts.
  OverlayRequest evolutionRequest({bool autoOpenWhenFree = true}) {
    return OverlayRequest(
      id: 'evolution',
      kind: ActiveOverlayKind.evolution,
      label: 'Evolve?',
      autoOpenWhenFree: autoOpenWhenFree,
      open: () {
        evolutionOpens++;
        evolution.open();
      },
    );
  }

  int evolutionOpens = 0;
}

/// Riverpod rebuilds dependents on a later event-loop turn; give the kind
/// listener and the drain microtask time to run.
Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('nothing open → the request opens at once', () async {
    final h = _Harness();
    final decision = await h.coordinator.requestOpen(
      h.evolutionRequest(),
      source: OverlayOpenSource.auto,
    );
    expect(decision, OverlayGateDecision.open);
    expect(h.evolutionOpens, 1);
    expect(h.kind, ActiveOverlayKind.evolution);
  });

  test('idle genesis is closed first, then evolution opens', () async {
    final h = _Harness();
    h.chat.showGenesis();
    expect(h.kind, ActiveOverlayKind.genesis);
    expect(h.container.read(activeOverlayBusyProvider), isFalse);

    final decision = await h.coordinator.requestOpen(
      h.evolutionRequest(),
      source: OverlayOpenSource.auto,
    );
    expect(decision, OverlayGateDecision.replace);
    expect(h.chat.collapses, 1);
    expect(h.evolutionOpens, 1);
    expect(h.kind, ActiveOverlayKind.evolution);
  });

  test('genesis mid-check is busy: a signal queues, same id dedupes', () async {
    final h = _Harness();
    h.chat.showGenesis(pendingCheck: true);
    expect(h.container.read(activeOverlayBusyProvider), isTrue);

    expect(
      await h.coordinator.requestOpen(
        h.evolutionRequest(),
        source: OverlayOpenSource.auto,
      ),
      OverlayGateDecision.queue,
    );
    expect(
      await h.coordinator.requestOpen(
        h.evolutionRequest(),
        source: OverlayOpenSource.auto,
      ),
      OverlayGateDecision.queue,
    );
    expect(h.state.queue.length, 1);
    expect(h.state.queue.single.label, 'Evolve?');
    expect(h.evolutionOpens, 0);
    expect(h.chat.collapses, 0);
  });

  test('queued request opens by itself when the busy overlay closes', () async {
    final h = _Harness();
    h.encounter.setStatus(EncounterStatus.combat);
    await h.coordinator.requestOpen(
      h.evolutionRequest(),
      source: OverlayOpenSource.auto,
    );
    expect(h.state.queue.length, 1);

    h.encounter.setStatus(EncounterStatus.idle);
    await _settle();
    expect(h.evolutionOpens, 1);
    expect(h.state.queue, isEmpty);
    expect(h.kind, ActiveOverlayKind.evolution);
  });

  test('tap-only request stays in the chip after the overlay closes', () async {
    final h = _Harness();
    h.encounter.setStatus(EncounterStatus.combat);
    await h.coordinator.requestOpen(
      h.evolutionRequest(autoOpenWhenFree: false),
      source: OverlayOpenSource.auto,
    );
    h.encounter.setStatus(EncounterStatus.idle);
    await _settle();
    expect(h.evolutionOpens, 0);
    expect(h.state.queue.length, 1);
  });

  test(
    'tap on a busy encounter asks; Leave exits it, Stay keeps the chip',
    () async {
      final h = _Harness();
      h.encounter.setStatus(EncounterStatus.combat);

      final decision = await h.coordinator.requestOpen(
        h.evolutionRequest(),
        source: OverlayOpenSource.userTap,
      );
      expect(decision, OverlayGateDecision.askLeave);
      expect(h.state.awaitingLeave?.id, 'evolution');
      expect(h.state.queue, isEmpty);

      h.coordinator.cancelLeave();
      expect(h.state.awaitingLeave, isNull);
      expect(h.state.queue.single.id, 'evolution');
      expect(h.evolutionOpens, 0);

      await h.coordinator.requestOpen(
        h.state.queue.single,
        source: OverlayOpenSource.userTap,
      );
      expect(h.state.queue, isEmpty);
      await h.coordinator.confirmLeave();
      expect(h.encounter.exits, 1);
      expect(h.evolutionOpens, 1);
      expect(h.kind, ActiveOverlayKind.evolution);
      expect(h.state.awaitingLeave, isNull);
    },
  );

  test('leaving an intro prompt declines it instead of exiting', () async {
    final h = _Harness();
    h.encounter.setStatus(EncounterStatus.introPrompt);
    await h.coordinator.requestOpen(
      h.evolutionRequest(),
      source: OverlayOpenSource.userTap,
    );
    await h.coordinator.confirmLeave();
    expect(h.encounter.declines, 1);
    expect(h.encounter.exits, 0);
    expect(h.evolutionOpens, 1);
  });

  test('same kind already open → nothing closes, nothing queues', () async {
    final h = _Harness();
    h.evolution.open(phase: EvolutionPhase.answering);
    final decision = await h.coordinator.requestOpen(
      h.evolutionRequest(),
      source: OverlayOpenSource.auto,
    );
    expect(decision, OverlayGateDecision.alreadyOpen);
    expect(h.evolution.dismisses, 0);
    expect(h.evolutionOpens, 0);
    expect(h.state.queue, isEmpty);
  });

  test('evolution mid-answer is busy; a ready question is not', () {
    final h = _Harness();
    h.evolution.open(phase: EvolutionPhase.answering);
    expect(h.container.read(activeOverlayBusyProvider), isTrue);
    h.evolution.open();
    expect(h.container.read(activeOverlayBusyProvider), isFalse);
  });
}
