import 'dart:async';

import 'package:logging/logging.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/game/providers/encounter_controller.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/features/overlay/providers/npc_talk_provider.dart';
import 'package:noa/features/programs/simple/simple_execution_state_provider.dart';
import 'package:noa/services/app_overlay_manager.dart';
import 'package:noa/services/overlay_gate.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'overlay_coordinator.g.dart';

final _log = Logger('OverlayCoordinator');

/// One thing that wants the interaction overlay.
class OverlayRequest {
  const OverlayRequest({
    required this.id,
    required this.kind,
    required this.label,
    required this.open,
    this.autoOpenWhenFree = true,
  });

  /// Dedupe key — a second request with the same id replaces the queued one
  /// (e.g. `evolution`, `pvp:<challengeId>`).
  final String id;
  final ActiveOverlayKind kind;

  /// Short chip text: "Evolve?", "PvP turn".
  final String label;

  /// Opens the overlay. Called only when the coordinator decided it may.
  final FutureOr<void> Function() open;

  /// Open by itself when the current overlay closes. `false` keeps it in the
  /// chip until the user taps (PvP opens only on a tap).
  final bool autoOpenWhenFree;
}

class OverlayCoordinatorState {
  const OverlayCoordinatorState({this.queue = const [], this.awaitingLeave});

  /// Arrivals held while another overlay was busy, oldest first.
  final List<OverlayRequest> queue;

  /// A user tap that needs "Leave current?" answered.
  final OverlayRequest? awaitingLeave;

  OverlayCoordinatorState copyWith({
    List<OverlayRequest>? queue,
    OverlayRequest? awaitingLeave,
    bool clearAwaitingLeave = false,
  }) {
    return OverlayCoordinatorState(
      queue: queue ?? this.queue,
      awaitingLeave: clearAwaitingLeave
          ? null
          : (awaitingLeave ?? this.awaitingLeave),
    );
  }
}

/// Phase 2 of the overlay coordinator: the gate, the queue and the leave
/// confirm. Openers call [requestOpen] instead of their notifier directly;
/// the decision rules live in [decideOverlayOpen].
@Riverpod(keepAlive: true)
class OverlayCoordinator extends _$OverlayCoordinator {
  @override
  OverlayCoordinatorState build() {
    // Container-level, not ref.listen: Riverpod 3 pauses a provider's own
    // subscriptions while nothing watches it (editor routes hide the chip
    // layer), and a paused listener would never drain the queue.
    final subscription = ref.container.listen<ActiveOverlayKind>(
      activeOverlayKindProvider,
      (previous, next) {
        if (next == ActiveOverlayKind.none &&
            previous != null &&
            previous != ActiveOverlayKind.none) {
          _drainWhenFree();
        }
      },
    );
    ref.onDispose(subscription.close);
    return const OverlayCoordinatorState();
  }

  /// An `open()` is running but its overlay has not set its state yet. The
  /// kind still reads none then; treat it as busy so a second request (or
  /// the drain) cannot open on top of it.
  bool _opening = false;

  Future<OverlayGateDecision> requestOpen(
    OverlayRequest request, {
    required OverlayOpenSource source,
  }) async {
    final active = ref.read(activeOverlayKindProvider);
    if (_opening && active == ActiveOverlayKind.none) {
      _log.info('[OVL] ${request.id} arrived mid-open → queue');
      _enqueue(request);
      return OverlayGateDecision.queue;
    }
    final busy =
        active != ActiveOverlayKind.none && ref.read(activeOverlayBusyProvider);
    final decision = decideOverlayOpen(
      active: active,
      activeBusy: busy,
      requested: request.kind,
      source: source,
    );
    _log.info(
      '[OVL] ${request.id} (${request.kind.name}, ${source.name}) '
      'active=${active.name} busy=$busy → ${decision.name}',
    );
    switch (decision) {
      case OverlayGateDecision.open:
        _removeQueued(request.id);
        await _run(request);
      case OverlayGateDecision.alreadyOpen:
        _removeQueued(request.id);
      case OverlayGateDecision.replace:
        _removeQueued(request.id);
        await _closeActive(active);
        await _run(request);
      case OverlayGateDecision.queue:
        _enqueue(request);
      case OverlayGateDecision.askLeave:
        _removeQueued(request.id);
        state = state.copyWith(awaitingLeave: request);
    }
    return decision;
  }

  /// "Leave" on the confirm: close what is open, then open the request.
  Future<void> confirmLeave() async {
    final request = state.awaitingLeave;
    if (request == null) {
      return;
    }
    state = state.copyWith(clearAwaitingLeave: true);
    final active = ref.read(activeOverlayKindProvider);
    if (active != ActiveOverlayKind.none) {
      await _closeActive(active);
    }
    await _run(request);
  }

  /// "Stay": keep the request in the chip so the user can come back to it.
  void cancelLeave() {
    final request = state.awaitingLeave;
    if (request == null) {
      return;
    }
    state = state.copyWith(clearAwaitingLeave: true);
    _enqueue(request);
  }

  /// Drop a queued request whose event no longer applies (expired invite,
  /// chapter closed elsewhere).
  void dismissQueued(String id) {
    _removeQueued(id);
  }

  void _enqueue(OverlayRequest request) {
    final queue = state.queue.where((r) => r.id != request.id).toList()
      ..add(request);
    state = state.copyWith(queue: queue);
  }

  void _removeQueued(String id) {
    if (!state.queue.any((r) => r.id == id)) {
      return;
    }
    state = state.copyWith(
      queue: state.queue.where((r) => r.id != id).toList(),
    );
  }

  Future<void> _run(OverlayRequest request) async {
    _opening = true;
    try {
      await request.open();
    } catch (e, st) {
      _log.warning('[OVL] open ${request.id} failed: $e', e, st);
    } finally {
      _opening = false;
    }
  }

  /// Runs after the active kind went back to none. Opens the oldest request
  /// that may open by itself; tap-only ones stay in the chip.
  void _drainWhenFree() {
    Future.microtask(() async {
      if (_opening ||
          ref.read(activeOverlayKindProvider) != ActiveOverlayKind.none) {
        return;
      }
      final index = state.queue.indexWhere((r) => r.autoOpenWhenFree);
      if (index < 0) {
        return;
      }
      final request = state.queue[index];
      _removeQueued(request.id);
      _log.info('[OVL] drain → ${request.id}');
      await _run(request);
    });
  }

  /// Closes the open overlay cleanly, then waits for the kind to read none so
  /// the next open does not land on top of a closing animation.
  Future<void> _closeActive(ActiveOverlayKind kind) async {
    switch (kind) {
      case ActiveOverlayKind.none:
        return;
      case ActiveOverlayKind.encounter:
        final encounter = ref.read(encounterControllerProvider.notifier);
        if (ref.read(encounterControllerProvider).status ==
            EncounterStatus.introPrompt) {
          encounter.declineEncounter();
        } else {
          encounter.exitEncounter();
        }
      case ActiveOverlayKind.genesis:
        ref.read(chatOverlayNotifierProvider.notifier).collapseOverlay();
      case ActiveOverlayKind.wizard:
        ref.read(challengeWizardProvider.notifier).dismiss();
      case ActiveOverlayKind.evolution:
        ref.read(evolutionNotifierProvider.notifier).dismiss();
        ref.read(namePromptNotifierProvider.notifier).dismiss();
      case ActiveOverlayKind.npcTalk:
        ref.read(npcTalkProvider.notifier).dismiss();
      case ActiveOverlayKind.program:
        ref.read(simpleExecutionStateNotifierProvider.notifier).stopExecution();
    }
    for (var i = 0; i < 30; i++) {
      if (ref.read(activeOverlayKindProvider) == ActiveOverlayKind.none) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    _log.warning('[OVL] ${kind.name} still active 1.5 s after close');
  }
}
