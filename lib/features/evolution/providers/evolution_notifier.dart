import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:noa/core/api/mappers/user_profile_from_api.dart';
import 'package:noa/core/api/repositories/evolution_repository.dart';
import 'package:noa/core/api/repositories/profile_repository.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/core/utils/vas_capability.dart';
import 'package:noa/features/avatar/current_user_avatar_provider.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/services/evolution_fcm_payload.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/evolution_payloads.dart';
import 'package:noa/models/api/profile_evolution.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/tts_audio_service.dart';

part 'evolution_conversation.dart';
part 'evolution_server_sync.dart';

final _log = Logger('EvolutionNotifier');

/// `evolution` from REST `GET /api/users/me/` only. [Profile.reload] falls back
/// to the WS `user.me` reply, which has no `evolution` field, and the cached
/// profile may predate the push — a null from either proves nothing.
final freshProfileEvolutionProvider =
    Provider<Future<ProfileEvolution?> Function()>((ref) {
      return () async {
        final json = await ref
            .read(profileRepositoryProvider)
            .fetchCurrentUserMap();
        return userProfileDetailFromApiJson(json).evolution;
      };
    });

/// Avatar evolution flow: `evolution_questions_ready` → "Evolve?" callout →
/// Genesis-style conversation (white question, blue answer) → POST → wait →
/// `evolution_complete` → completion bubble → profile reload → dismiss.
///
/// keepAlive (plain [NotifierProvider]) so a ready-but-unanswered evolution
/// survives tab changes; MMKV via [EvolutionPendingStore] survives restarts.
class EvolutionNotifier extends Notifier<EvolutionState>
    with _EvolutionServerSync, _EvolutionConversation {
  /// Minimum time the blue player-answer bubble stays visible before the next
  /// question (mirrors the Genesis windup).
  static const Duration playerAnswerWindup = Duration(seconds: 2);

  /// How long "Your avatar is changing…" stays up before the overlay closes.
  /// The result arrives later via `evolution_complete`, which reopens it.
  static const Duration submittedAutoClose = Duration(milliseconds: 2500);

  /// While submitted, ask the server this often whether the evolution is
  /// done: `evolution_complete` is sent once and can be missed.
  static const Duration submittedCheckInterval = Duration(seconds: 60);

  /// Still processing this long after the answers → "tap to check" callout,
  /// and the periodic check stops: `GET /users/me` is a heavy endpoint and a
  /// backend job stuck on processing would otherwise be polled forever.
  /// App resume and the callout tap still check.
  static const Duration submittedStaleAfter = Duration(minutes: 10);

  /// Same question still `pending` on the server this long after the answers
  /// were sent = the pipeline failed and reset it (missed `evolution_failed`).
  /// Shorter than this it may just not be picked up yet: the server flips
  /// pending → processing only when avatar_service starts the job.
  static const Duration submittedPickupGrace = Duration(minutes: 2);

  /// Race token for the windup: a close/reset during the wait must not
  /// advance a stale conversation.
  @override
  int _answerGeneration = 0;

  @override
  EvolutionState build() {
    // Profile `evolution` is the server truth for a missed push: seed the
    // callout from it on every profile load / reload.
    ref.listen(profileProvider, (previous, next) {
      applyProfileEvolution(next.value?.evolution);
    });
    ref.onDispose(_stopSubmittedWatch);
    // Sign-out invalidates this provider: an answer still in flight for the
    // old player must not land on the new one (or touch a disposed notifier).
    ref.onDispose(() => _answerGeneration++);
    listenSelf((previous, next) {
      final was = previous?.phase == EvolutionPhase.submitted;
      final now = next.phase == EvolutionPhase.submitted;
      if (now && !was) {
        _startSubmittedWatch();
      } else if (was && !now) {
        _stopSubmittedWatch();
      }
    });
    final pending = ref.read(evolutionPendingStoreProvider).read();
    if (pending == null) {
      return const EvolutionState();
    }
    _log.info(
      'Restored pending evolution question=${pending.questionId} '
      'submitted=${pending.submitted}',
    );
    if (pending.submitted) {
      _submittedAt = pending.submittedAt ?? DateTime.now();
      // Cold start: the push may have been sent while the app was dead.
      _startSubmittedWatch(checkNow: true);
    }
    return EvolutionState(
      phase: pending.submitted
          ? EvolutionPhase.submitted
          : EvolutionPhase.ready,
      pendingQuestionId: pending.questionId,
      evolutionLevel: pending.evolutionLevel,
      failureNotice: pending.submitted ? null : pending.failureNotice,
    );
  }

  @override
  EvolutionPendingStore get _store => ref.read(evolutionPendingStoreProvider);

  /// Routes a parsed `evolution_*` message (WS, foreground FCM, or tap).
  void handleEvent(EvolutionEvent event) {
    if (event.isQuestionsReady) {
      _onQuestionsReady(event);
      return;
    }
    if (event.isComplete) {
      _onComplete(event);
      return;
    }
    if (event.isFailed) {
      _onFailed(event);
    }
  }

  /// `evolution_failed`: the server gave up and reset the question to
  /// unanswered. Back to the "Hey, lets talk" callout; the reason shows on
  /// its next tap.
  void _onFailed(EvolutionEvent event) {
    final questionId = event.questionId ?? state.pendingQuestionId;
    final waiting =
        state.phase == EvolutionPhase.submitted ||
        state.phase == EvolutionPhase.idle ||
        (state.phase == EvolutionPhase.ready && !state.conversationOpen);
    if (questionId == null ||
        !waiting ||
        (state.pendingQuestionId != null &&
            state.pendingQuestionId != questionId)) {
      // Another question, already complete, or a late duplicate while the
      // user is answering again.
      return;
    }
    final body = event.body?.trim();
    _markFailed(
      questionId: questionId,
      evolutionLevel: event.evolutionLevel ?? state.evolutionLevel ?? 0,
      reason: body != null && body.isNotEmpty
          ? body
          : InteractionConstants.evolutionFailedLine,
    );
  }

  void _onQuestionsReady(EvolutionEvent event) {
    final questionId = event.questionId;
    if (questionId == null) {
      _log.warning('evolution_questions_ready without question_id');
      return;
    }
    if (state.pendingQuestionId == questionId &&
        state.phase != EvolutionPhase.idle &&
        state.phase != EvolutionPhase.complete) {
      return;
    }
    final level = event.evolutionLevel ?? 0;
    _answerGeneration++;
    state = EvolutionState(
      phase: EvolutionPhase.ready,
      pendingQuestionId: questionId,
      evolutionLevel: level,
    );
    unawaited(
      _store.write(
        EvolutionPendingRecord(
          questionId: questionId,
          evolutionLevel: level,
          submitted: false,
        ),
      ),
    );
  }

  void _onComplete(EvolutionEvent event) {
    final payload = EvolutionCompletePayload.fromFlat(
      event.flat,
      title: event.title,
      body: event.body,
    );
    _answerGeneration++;
    state = state.copyWith(
      phase: EvolutionPhase.complete,
      completion: payload,
      evolutionLevel: payload.evolutionLevel,
      clearError: true,
      clearLastPlayerAnswer: true,
      pendingCheck: false,
      questionTick: state.questionTick + 1,
      submittedStale: false,
    );
    unawaited(_store.clear());
    unawaited(_refreshAvatar());
  }

  /// Backend regenerates the avatar and bumps `avatarVersion` on
  /// `GET /api/users/me/`; the push carries no URL, so reload the profile.
  @override
  Future<void> _refreshAvatar() async {
    try {
      await ref.read(profileProvider.notifier).reload();
      ref.invalidate(cachedAvatarBytesProvider);
    } catch (e) {
      _log.warning('Profile reload after evolution_complete failed: $e');
    }
  }
}

final evolutionNotifierProvider =
    NotifierProvider<EvolutionNotifier, EvolutionState>(EvolutionNotifier.new);
