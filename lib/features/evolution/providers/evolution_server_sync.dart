part of 'evolution_notifier.dart';

/// Server truth for [EvolutionNotifier]: seeds the callout from the profile,
/// and while "Evolving…" is showing asks the server itself whether the
/// evolution finished or failed (a push is sent once and can be missed).
mixin _EvolutionServerSync on Notifier<EvolutionState> {
  // Owned by [EvolutionNotifier].
  int get _answerGeneration;
  set _answerGeneration(int value);
  EvolutionPendingStore get _store;
  Future<void> _refreshAvatar();

  Timer? _submittedCheckTimer;
  bool _submittedCheckInFlight = false;
  DateTime? _submittedAt;

  /// Reconciles the callout with `GET /api/users/me/` `evolution`.
  ///
  /// Server says pending / processing → show "Evolve?" / "Evolving…" even if
  /// the push never arrived. Null is ignored: the cached profile on cold start
  /// may predate the push, and `evolution_complete` already clears the row.
  /// Never touches an open conversation or a completion waiting for dismiss.
  void applyProfileEvolution(ProfileEvolution? evolution) {
    if (evolution == null ||
        state.conversationOpen ||
        state.phase == EvolutionPhase.complete) {
      return;
    }
    final id = evolution.pendingQuestionId;
    if (id <= 0) {
      return;
    }
    final level = evolution.evolutionLevel;
    if (evolution.isPending) {
      final alreadyKnown =
          state.pendingQuestionId == id && state.phase != EvolutionPhase.idle;
      if (alreadyKnown) {
        return;
      }
      _log.info('Profile reports pending evolution question=$id level=$level');
      _answerGeneration++;
      state = EvolutionState(
        phase: EvolutionPhase.ready,
        pendingQuestionId: id,
        evolutionLevel: level,
      );
      unawaited(
        _store.write(
          EvolutionPendingRecord(
            questionId: id,
            evolutionLevel: level,
            submitted: false,
          ),
        ),
      );
      return;
    }
    if (evolution.isProcessing) {
      if (state.phase == EvolutionPhase.submitted &&
          state.pendingQuestionId == id) {
        return;
      }
      _log.info('Profile reports evolution in progress question=$id');
      _answerGeneration++;
      _submittedAt = DateTime.now();
      state = EvolutionState(
        phase: EvolutionPhase.submitted,
        pendingQuestionId: id,
        evolutionLevel: level,
      );
      unawaited(
        _store.write(
          EvolutionPendingRecord(
            questionId: id,
            evolutionLevel: level,
            submitted: true,
            submittedAt: _submittedAt,
          ),
        ),
      );
    }
  }

  /// Reconciles "Evolving…" with a profile that is known to come from the
  /// network ([freshProfileEvolutionProvider]). Anything other than
  /// "this question is still open" means the evolution ended while the
  /// `evolution_complete` push was missed: clear and reload the avatar. No
  /// completion overlay (the reveal text only travels on the push; the inbox
  /// notification still carries it).
  void applyFreshProfileEvolution(ProfileEvolution? evolution) {
    if (state.phase != EvolutionPhase.submitted) {
      applyProfileEvolution(evolution);
      return;
    }
    final sameQuestion =
        evolution != null &&
        evolution.pendingQuestionId == state.pendingQuestionId;
    if (sameQuestion) {
      // Right after the POST the server still says pending (see
      // [submittedPickupGrace]); resetting then would let the user answer
      // twice. Past the grace, pending means the pipeline failed and handed
      // the question back.
      final since = _submittedAt;
      final handedBack =
          evolution.isPending &&
          since != null &&
          DateTime.now().difference(since) >=
              EvolutionNotifier.submittedPickupGrace;
      if (handedBack) {
        _markFailed(
          questionId: evolution.pendingQuestionId,
          evolutionLevel: evolution.evolutionLevel,
          reason: InteractionConstants.evolutionFailedLine,
        );
      }
      return;
    }
    _log.info(
      'Evolution question=${state.pendingQuestionId} no longer processing on '
      'the server — clearing "Evolving…"',
    );
    _answerGeneration++;
    state = const EvolutionState();
    unawaited(_store.clear());
    unawaited(_refreshAvatar());
    // A newer open question (different id) seeds its own callout.
    applyProfileEvolution(evolution);
  }

  /// One server check while submitted (timer, app resume, callout tap).
  /// Skipped offline; a failed request just waits for the next tick.
  Future<void> checkSubmittedNow() async {
    if (state.phase != EvolutionPhase.submitted || _submittedCheckInFlight) {
      return;
    }
    // Game features off: evolution stops server-side; no need to poll.
    if (!ref.read(appStateManagerProvider).gameMode) {
      return;
    }
    _markSubmittedStaleIfDue();
    if (!ref.read(isConnectedProvider)) {
      return;
    }
    _submittedCheckInFlight = true;
    try {
      final evolution = await ref.read(freshProfileEvolutionProvider)();
      if (!ref.mounted) {
        return;
      }
      applyFreshProfileEvolution(evolution);
    } catch (e) {
      _log.info('Evolution status check failed: $e');
    } finally {
      _submittedCheckInFlight = false;
    }
  }

  void _startSubmittedWatch({bool checkNow = false}) {
    _submittedCheckTimer?.cancel();
    _submittedAt ??= DateTime.now();
    _submittedCheckTimer = Timer.periodic(
      EvolutionNotifier.submittedCheckInterval,
      (_) {
        unawaited(checkSubmittedNow());
      },
    );
    // Called from build / listenSelf: never write state from inside those.
    scheduleMicrotask(() {
      if (!ref.mounted) {
        return;
      }
      _markSubmittedStaleIfDue();
      if (checkNow) {
        unawaited(checkSubmittedNow());
      }
    });
  }

  void _stopSubmittedWatch() {
    _submittedCheckTimer?.cancel();
    _submittedCheckTimer = null;
    _submittedAt = null;
  }

  void _markSubmittedStaleIfDue() {
    final since = _submittedAt;
    if (since == null ||
        state.phase != EvolutionPhase.submitted ||
        state.submittedStale) {
      return;
    }
    if (DateTime.now().difference(since) >=
        EvolutionNotifier.submittedStaleAfter) {
      _submittedCheckTimer?.cancel();
      _submittedCheckTimer = null;
      state = state.copyWith(submittedStale: true);
    }
  }

  void _markFailed({
    required int questionId,
    required int evolutionLevel,
    required String reason,
  }) {
    _log.info('Evolution question=$questionId failed — back to ready');
    _answerGeneration++;
    state = EvolutionState(
      phase: EvolutionPhase.ready,
      pendingQuestionId: questionId,
      evolutionLevel: evolutionLevel,
      failureNotice: reason,
    );
    unawaited(
      _store.write(
        EvolutionPendingRecord(
          questionId: questionId,
          evolutionLevel: evolutionLevel,
          submitted: false,
          failureNotice: reason,
        ),
      ),
    );
  }
}
