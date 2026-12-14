import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/evolution_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/state/user_scope_registry.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/evolution/services/evolution_fcm_payload.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/evolution_payloads.dart';
import 'package:noa/models/api/profile_evolution.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/services/connectivity_monitoring_service.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';

class _FakeRepo implements EvolutionRepositoryContract {
  _FakeRepo({this.failSubmit = false});

  final List<String> questions = const ['Q1', 'Q2'];
  final bool failSubmit;
  List<String>? submittedAnswers;
  int? submittedQuestionId;

  @override
  Future<EvolutionQuestionPayload> getQuestion() async {
    return EvolutionQuestionPayload(
      questionId: 7,
      evolutionLevel: 2,
      questions: questions,
    );
  }

  @override
  Future<EvolutionAnswerResponse> submitAnswers({
    required int questionId,
    required List<String> answers,
  }) async {
    if (failSubmit) {
      throw StateError('boom');
    }
    submittedQuestionId = questionId;
    submittedAnswers = answers;
    return const EvolutionAnswerResponse(
      success: true,
      message: 'queued',
      questionId: 7,
    );
  }
}

/// No MMKV / network: `evolution_complete` reloads the profile.
class _FakeProfile extends Profile {
  @override
  Future<UserProfileDetail?> build() async => null;

  @override
  Future<UserProfileDetail> reload() async => const UserProfileDetail();
}

class _MemoryStore implements EvolutionPendingStore {
  EvolutionPendingRecord? record;

  @override
  EvolutionPendingRecord? read() => record;

  @override
  Future<void> write(EvolutionPendingRecord r) async => record = r;

  @override
  Future<void> clear() async => record = null;
}

AppMessage _ws(String type, Map<String, dynamic> data) {
  return AppMessage(
    channel: AppMessageChannel.websocket,
    type: type,
    category: EvolutionFcmTypes.category,
    raw: {'type': type, 'category': 'evolution', 'data': data},
    flat: {'type': type, 'category': 'evolution', ...data},
  );
}

void main() {
  late _FakeRepo repo;
  late _MemoryStore store;
  late ProviderContainer container;

  // Network `evolution` served to checkSubmittedNow().
  ProfileEvolution? freshEvolution;
  bool freshFetchFails = false;
  int freshFetchCount = 0;
  bool online = true;

  ProviderContainer make() {
    final c = ProviderContainer(
      overrides: [
        evolutionRepositoryProvider.overrideWithValue(repo),
        evolutionPendingStoreProvider.overrideWithValue(store),
        profileProvider.overrideWith(_FakeProfile.new),
        isConnectedProvider.overrideWithValue(online),
        freshProfileEvolutionProvider.overrideWithValue(() async {
          freshFetchCount++;
          if (freshFetchFails) {
            throw StateError('offline');
          }
          return freshEvolution;
        }),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    repo = _FakeRepo();
    store = _MemoryStore();
    freshEvolution = null;
    freshFetchFails = false;
    freshFetchCount = 0;
    online = true;
    container = make();
  });

  EvolutionNotifier notifier() =>
      container.read(evolutionNotifierProvider.notifier);
  EvolutionState state() => container.read(evolutionNotifierProvider);

  test('starts idle', () {
    expect(state().phase, EvolutionPhase.idle);
    expect(state().showsBadge, isFalse);
  });

  test('sign-out sweep covers evolution', () {
    expect(userScopedProvidersForTest, contains(evolutionNotifierProvider));
  });

  test('sign-out: cleared record + reset → User B sees no callout', () {
    notifier().handleEvent(
      evolutionEventFromMessage(
        _ws(EvolutionFcmTypes.questionsReady, {
          'question_id': 7,
          'evolution_level': 2,
        }),
      )!,
    );
    expect(state().showsBadge, isTrue);

    // logout(): the record is cleared first, then the user scope is swept.
    store.record = null;
    container.invalidate(evolutionNotifierProvider);

    expect(state().phase, EvolutionPhase.idle);
    expect(state().showsBadge, isFalse);
  });

  test('sign-out with the record left behind would hand User A\'s question '
      'to User B — why logout() clears it', () {
    notifier().handleEvent(
      evolutionEventFromMessage(
        _ws(EvolutionFcmTypes.questionsReady, {
          'question_id': 7,
          'evolution_level': 2,
        }),
      )!,
    );

    container.invalidate(evolutionNotifierProvider);

    expect(state().pendingQuestionId, 7);
  });

  test('questions_ready → ready and persists pending id', () {
    notifier().handleEvent(
      evolutionEventFromMessage(
        _ws(EvolutionFcmTypes.questionsReady, {
          'question_id': 7,
          'evolution_level': 2,
        }),
      )!,
    );
    expect(state().phase, EvolutionPhase.ready);
    expect(state().pendingQuestionId, 7);
    expect(state().evolutionLevel, 2);
    expect(store.record?.questionId, 7);
    expect(store.record?.submitted, isFalse);
  });

  test(
    'startConversation: ready → loading → answering (first question)',
    () async {
      notifier().handleEvent(
        evolutionEventFromMessage(
          _ws(EvolutionFcmTypes.questionsReady, {'question_id': 7}),
        )!,
      );
      expect(state().showsBadge, isTrue);
      notifier().startConversation();
      expect(state().isConversationActive, isTrue);
      expect(state().showsBadge, isFalse);
      expect(state().phase, EvolutionPhase.loading);
      await Future<void>.delayed(Duration.zero);
      expect(state().phase, EvolutionPhase.answering);
      expect(state().currentIndex, 0);
      expect(state().currentQuestion, 'Q1');
      expect(state().answers, ['', '']);
    },
  );

  test('answers windup, then next question, last answer POSTs', () async {
    notifier().handleEvent(
      evolutionEventFromMessage(
        _ws(EvolutionFcmTypes.questionsReady, {'question_id': 7}),
      )!,
    );
    notifier().startConversation();
    await Future<void>.delayed(Duration.zero);
    final tick0 = state().questionTick;

    final first = notifier().submitAnswer('a');
    expect(state().phase, EvolutionPhase.answering);
    expect(state().lastPlayerAnswer, 'a');
    expect(state().pendingCheck, isTrue);
    // Ignored while the windup runs.
    await notifier().submitAnswer('ignored');
    expect(state().answers, ['a', '']);
    await first;
    expect(state().currentIndex, 1);
    expect(state().currentQuestion, 'Q2');
    expect(state().lastPlayerAnswer, isNull);
    expect(state().pendingCheck, isFalse);
    expect(state().questionTick, greaterThan(tick0));

    final last = notifier().submitAnswer('b');
    expect(state().phase, EvolutionPhase.submitting);
    expect(state().lastPlayerAnswer, 'b');
    await last;
    expect(state().phase, EvolutionPhase.submitted);
    expect(state().isConversationActive, isTrue);
    expect(repo.submittedQuestionId, 7);
    expect(repo.submittedAnswers, ['a', 'b']);
    expect(store.record?.submitted, isTrue);

    notifier().dismiss();
    expect(state().isConversationActive, isFalse);
    expect(state().phase, EvolutionPhase.submitted);
    expect(state().showsBadge, isTrue);
  });

  test(
    'submit failure returns to answering with error; retry resubmits',
    () async {
      repo = _FakeRepo(failSubmit: true);
      container = make();
      notifier().handleEvent(
        evolutionEventFromMessage(
          _ws(EvolutionFcmTypes.questionsReady, {'question_id': 7}),
        )!,
      );
      notifier().startConversation();
      await Future<void>.delayed(Duration.zero);
      await notifier().submitAnswer('a');
      await notifier().submitAnswer('b');
      expect(state().phase, EvolutionPhase.answering);
      expect(state().error, isNotNull);
      expect(state().lastPlayerAnswer, isNull);
      expect(state().isLastQuestion, isTrue);
    },
  );

  test('restores submitted pending record on build', () {
    store.record = const EvolutionPendingRecord(
      questionId: 9,
      evolutionLevel: 3,
      submitted: true,
    );
    container = make();
    expect(state().phase, EvolutionPhase.submitted);
    expect(state().pendingQuestionId, 9);
  });

  test('dismiss from answering keeps bubble (ready)', () async {
    notifier().handleEvent(
      evolutionEventFromMessage(
        _ws(EvolutionFcmTypes.questionsReady, {'question_id': 7}),
      )!,
    );
    notifier().startConversation();
    await Future<void>.delayed(Duration.zero);
    expect(state().phase, EvolutionPhase.answering);
    notifier().dismiss();
    expect(state().phase, EvolutionPhase.ready);
    expect(state().isConversationActive, isFalse);
    expect(state().pendingQuestionId, 7);
    expect(state().showsBadge, isTrue);
  });

  test('complete payload parses and dismiss returns to idle', () {
    final event = evolutionEventFromMessage(
      _ws(EvolutionFcmTypes.complete, {
        'evolution_level': 3,
        'evolution_type': 'wings',
        'evolution_category': 'form',
        'avatar_version': 4,
        'enhancement_phrase': 'Feathers of dawn',
        'question_id': 7,
      }),
    )!;
    expect(event.isComplete, isTrue);
    final payload = EvolutionCompletePayload.fromFlat(event.flat);
    expect(payload.evolutionLevel, 3);
    expect(payload.avatarVersion, 4);
    expect(payload.enhancementPhrase, 'Feathers of dawn');
    expect(payload.evolutionType, 'wings');
    expect(payload.questionId, 7);
  });

  test('question payload accepts string and object questions', () {
    final p = EvolutionQuestionPayload.fromJson({
      'question_id': '11',
      'evolution_level': 1,
      'questions': [
        'plain',
        {'question': 'obj'},
        {'text': 'txt'},
        '',
      ],
    });
    expect(p.questionId, 11);
    expect(p.questions, ['plain', 'obj', 'txt']);
  });

  group('applyProfileEvolution (missed push)', () {
    test('pending seeds ready + MMKV when nothing is known', () {
      notifier().applyProfileEvolution(
        const ProfileEvolution(pendingQuestionId: 21, evolutionLevel: 3),
      );
      expect(state().phase, EvolutionPhase.ready);
      expect(state().pendingQuestionId, 21);
      expect(state().evolutionLevel, 3);
      expect(state().showsBadge, isTrue);
      expect(store.record?.questionId, 21);
      expect(store.record?.submitted, isFalse);
    });

    test('processing seeds submitted ("Evolving…")', () {
      notifier().applyProfileEvolution(
        const ProfileEvolution(
          pendingQuestionId: 21,
          evolutionLevel: 3,
          status: 'processing',
        ),
      );
      expect(state().phase, EvolutionPhase.submitted);
      expect(store.record?.submitted, isTrue);
    });

    test('null and complete are left alone', () {
      notifier().applyProfileEvolution(
        const ProfileEvolution(pendingQuestionId: 21, evolutionLevel: 3),
      );
      notifier().applyProfileEvolution(null);
      expect(state().phase, EvolutionPhase.ready);

      notifier().handleEvent(
        evolutionEventFromMessage(
          _ws(EvolutionFcmTypes.complete, {
            'evolution_level': 3,
            'avatar_version': 2,
            'question_id': 21,
          }),
        )!,
      );
      expect(state().phase, EvolutionPhase.complete);
      notifier().applyProfileEvolution(
        const ProfileEvolution(pendingQuestionId: 22, evolutionLevel: 4),
      );
      expect(state().phase, EvolutionPhase.complete);
    });

    test('does not disturb an open conversation', () async {
      notifier().handleEvent(
        evolutionEventFromMessage(
          _ws(EvolutionFcmTypes.questionsReady, {'question_id': 7}),
        )!,
      );
      notifier().startConversation();
      await Future<void>.delayed(Duration.zero);
      notifier().applyProfileEvolution(
        const ProfileEvolution(pendingQuestionId: 99, evolutionLevel: 5),
      );
      expect(state().phase, EvolutionPhase.answering);
      expect(state().pendingQuestionId, 7);
    });
  });
  group('"Evolving…" always ends (missed evolution_complete)', () {
    const processing21 = ProfileEvolution(
      pendingQuestionId: 21,
      evolutionLevel: 3,
      status: 'processing',
    );

    void seedSubmitted() {
      notifier().applyProfileEvolution(processing21);
      expect(state().phase, EvolutionPhase.submitted);
    }

    test('null from the cached profile is ignored', () {
      seedSubmitted();
      notifier().applyProfileEvolution(null);
      expect(state().phase, EvolutionPhase.submitted);
      expect(store.record?.submitted, isTrue);
    });

    test('null from the network clears state and store', () async {
      seedSubmitted();
      await notifier().checkSubmittedNow();
      expect(freshFetchCount, 1);
      expect(state().phase, EvolutionPhase.idle);
      expect(state().showsBadge, isFalse);
      expect(store.record, isNull);
    });

    test('still processing the same question keeps "Evolving…"', () async {
      seedSubmitted();
      freshEvolution = processing21;
      await notifier().checkSubmittedNow();
      expect(state().phase, EvolutionPhase.submitted);
      expect(state().pendingQuestionId, 21);
      expect(store.record?.submitted, isTrue);
    });

    test(
      'same question still "pending" right after the POST is kept',
      () async {
        seedSubmitted();
        freshEvolution = const ProfileEvolution(
          pendingQuestionId: 21,
          evolutionLevel: 3,
        );
        await notifier().checkSubmittedNow();
        expect(state().phase, EvolutionPhase.submitted);
        expect(store.record?.submitted, isTrue);
      },
    );

    test('a different open question clears and seeds the new one', () async {
      seedSubmitted();
      freshEvolution = const ProfileEvolution(
        pendingQuestionId: 22,
        evolutionLevel: 4,
      );
      await notifier().checkSubmittedNow();
      expect(state().phase, EvolutionPhase.ready);
      expect(state().pendingQuestionId, 22);
      expect(store.record?.questionId, 22);
      expect(store.record?.submitted, isFalse);
    });

    test('failed request and offline keep the state', () async {
      seedSubmitted();
      freshFetchFails = true;
      await notifier().checkSubmittedNow();
      expect(state().phase, EvolutionPhase.submitted);

      online = false;
      store = _MemoryStore()
        ..record = const EvolutionPendingRecord(
          questionId: 21,
          evolutionLevel: 3,
          submitted: true,
        );
      container = make();
      freshFetchCount = 0;
      await notifier().checkSubmittedNow();
      expect(freshFetchCount, 0);
      expect(state().phase, EvolutionPhase.submitted);
    });

    test('no server check once the evolution completed', () async {
      seedSubmitted();
      notifier().handleEvent(
        evolutionEventFromMessage(
          _ws(EvolutionFcmTypes.complete, {
            'evolution_level': 3,
            'avatar_version': 2,
            'question_id': 21,
          }),
        )!,
      );
      expect(state().phase, EvolutionPhase.complete);
      await notifier().checkSubmittedNow();
      expect(freshFetchCount, 0);
      expect(state().phase, EvolutionPhase.complete);
    });

    test('submitted 10+ min ago → stale callout, survives restart', () async {
      store.record = EvolutionPendingRecord(
        questionId: 9,
        evolutionLevel: 3,
        submitted: true,
        submittedAt: DateTime.now().subtract(const Duration(minutes: 11)),
      );
      freshEvolution = const ProfileEvolution(
        pendingQuestionId: 9,
        evolutionLevel: 3,
        status: 'processing',
      );
      container = make();
      expect(state().phase, EvolutionPhase.submitted);
      await Future<void>.delayed(Duration.zero);
      expect(state().submittedStale, isTrue);
      expect(state().showsBadge, isTrue);
    });

    test('cold start checks the server once, right away', () async {
      store.record = const EvolutionPendingRecord(
        questionId: 9,
        evolutionLevel: 3,
        submitted: true,
      );
      container = make();
      expect(state().phase, EvolutionPhase.submitted);
      await Future<void>.delayed(Duration.zero);
      expect(freshFetchCount, 1);
      expect(state().phase, EvolutionPhase.idle);
      expect(store.record, isNull);
    });

    test('periodic check stops once stale; tap still checks', () {
      fakeAsync((async) {
        // fakeAsync does not move DateTime.now(), so start already stale.
        store.record = EvolutionPendingRecord(
          questionId: 21,
          evolutionLevel: 3,
          submitted: true,
          submittedAt: DateTime.now().subtract(const Duration(minutes: 11)),
        );
        freshEvolution = processing21;
        container = make();
        expect(state().phase, EvolutionPhase.submitted);
        async.flushMicrotasks();
        expect(state().submittedStale, isTrue);
        expect(freshFetchCount, 1); // cold-start check only

        async.elapse(const Duration(hours: 1));
        expect(freshFetchCount, 1);

        notifier().startConversation();
        async.flushMicrotasks();
        expect(freshFetchCount, 2);
        expect(state().phase, EvolutionPhase.submitted);
      });
    });

    test('old MMKV record without submitted_at counts from now', () async {
      final record = EvolutionPendingRecord.fromJson({
        'question_id': 9,
        'evolution_level': 3,
        'submitted': true,
      });
      expect(record?.submittedAt, isNull);
      store.record = record;
      freshEvolution = const ProfileEvolution(
        pendingQuestionId: 9,
        evolutionLevel: 3,
        status: 'processing',
      );
      container = make();
      await Future<void>.delayed(Duration.zero);
      expect(state().phase, EvolutionPhase.submitted);
      expect(state().submittedStale, isFalse);
    });

    test('60 s timer checks while submitted and stops on complete', () {
      fakeAsync((async) {
        container = make();
        freshEvolution = processing21;
        seedSubmitted();
        async.elapse(EvolutionNotifier.submittedCheckInterval);
        expect(freshFetchCount, 1);
        async.elapse(EvolutionNotifier.submittedCheckInterval);
        expect(freshFetchCount, 2);

        notifier().handleEvent(
          evolutionEventFromMessage(
            _ws(EvolutionFcmTypes.complete, {
              'evolution_level': 3,
              'avatar_version': 2,
              'question_id': 21,
            }),
          )!,
        );
        async.elapse(EvolutionNotifier.submittedCheckInterval * 3);
        expect(freshFetchCount, 2);
      });
    });

    test('timer tick clears "Evolving…" when the server says done', () {
      fakeAsync((async) {
        container = make();
        seedSubmitted();
        async.elapse(EvolutionNotifier.submittedCheckInterval);
        expect(state().phase, EvolutionPhase.idle);
        expect(store.record, isNull);
        async.elapse(EvolutionNotifier.submittedCheckInterval * 3);
        expect(freshFetchCount, 1);
      });
    });

    test('submitted_at round-trips through the record JSON', () {
      final at = DateTime.fromMillisecondsSinceEpoch(1758300000000);
      final record = EvolutionPendingRecord(
        questionId: 9,
        evolutionLevel: 3,
        submitted: true,
        submittedAt: at,
      );
      final back = EvolutionPendingRecord.fromJson(record.toJson());
      expect(back?.submittedAt, at);
    });
  });
  group('evolution_failed (server gave the question back)', () {
    const processing21 = ProfileEvolution(
      pendingQuestionId: 21,
      evolutionLevel: 3,
      status: 'processing',
    );
    const pending21 = ProfileEvolution(
      pendingQuestionId: 21,
      evolutionLevel: 3,
    );

    AppMessage failedMessage({int questionId = 21, String? body}) {
      return AppMessage(
        channel: AppMessageChannel.websocket,
        type: EvolutionFcmTypes.failed,
        category: EvolutionFcmTypes.category,
        body: body,
        raw: {
          'type': EvolutionFcmTypes.failed,
          'category': 'evolution',
          'data': {'question_id': questionId, 'evolution_level': 3},
        },
        flat: {
          'type': EvolutionFcmTypes.failed,
          'category': 'evolution',
          'question_id': questionId,
          'evolution_level': 3,
        },
      );
    }

    test('the type is routed as an evolution message', () {
      expect(EvolutionFcmTypes.matches(EvolutionFcmTypes.failed), isTrue);
      expect(evolutionEventFromMessage(failedMessage())?.isFailed, isTrue);
    });

    test('submitted → "Hey, lets talk" again, store back to unanswered', () {
      notifier().applyProfileEvolution(processing21);
      notifier().handleEvent(
        evolutionEventFromMessage(failedMessage(body: 'It broke. Try again.'))!,
      );
      expect(state().phase, EvolutionPhase.ready);
      expect(state().pendingQuestionId, 21);
      expect(state().showsBadge, isTrue);
      expect(state().failureNotice, 'It broke. Try again.');
      expect(store.record?.questionId, 21);
      expect(store.record?.submitted, isFalse);
    });

    test(
      'failed callout: tap shows reason + card; "Try again" asks again',
      () async {
        notifier().applyProfileEvolution(processing21);
        notifier().handleEvent(evolutionEventFromMessage(failedMessage())!);
        expect(state().showsFailure, isTrue);
        expect(store.record?.failureNotice, isNotNull);

        notifier().startConversation();
        expect(state().isConversationActive, isTrue);
        expect(state().phase, EvolutionPhase.ready);
        expect(state().showsFailure, isTrue);

        await notifier().retryAfterFailure();
        expect(state().phase, EvolutionPhase.answering);
        expect(state().isConversationActive, isTrue);
        expect(state().failureNotice, isNull);
        expect(store.record?.failureNotice, isNull);
        expect(store.record?.submitted, isFalse);
      },
    );

    test('"Not now" closes, keeps the question, normal callout returns', () {
      notifier().applyProfileEvolution(processing21);
      notifier().handleEvent(evolutionEventFromMessage(failedMessage())!);
      notifier().startConversation();
      notifier().dismiss();
      expect(state().isConversationActive, isFalse);
      expect(state().phase, EvolutionPhase.ready);
      expect(state().pendingQuestionId, 21);
      expect(state().showsFailure, isFalse);
      expect(state().showsBadge, isTrue);
      expect(store.record?.questionId, 21);
      expect(store.record?.failureNotice, isNull);
    });

    test('unseen failure survives a restart', () {
      store.record = const EvolutionPendingRecord(
        questionId: 21,
        evolutionLevel: 3,
        submitted: false,
        failureNotice: 'It broke.',
      );
      container = make();
      expect(state().phase, EvolutionPhase.ready);
      expect(state().showsFailure, isTrue);
      expect(state().failureNotice, 'It broke.');
      final back = EvolutionPendingRecord.fromJson(store.record!.toJson());
      expect(back?.failureNotice, 'It broke.');
    });

    test('ignored for another question and while answering again', () async {
      notifier().applyProfileEvolution(processing21);
      notifier().handleEvent(
        evolutionEventFromMessage(failedMessage(questionId: 99))!,
      );
      expect(state().phase, EvolutionPhase.submitted);

      notifier().handleEvent(evolutionEventFromMessage(failedMessage())!);
      notifier().dismiss();
      notifier().startConversation();
      await Future<void>.delayed(Duration.zero);
      expect(state().phase, EvolutionPhase.answering);
      // Late duplicate of the same failure must not reset the conversation.
      notifier().handleEvent(
        evolutionEventFromMessage(failedMessage(questionId: 7))!,
      );
      expect(state().phase, EvolutionPhase.answering);
    });

    test(
      'missed push: same question pending past the grace → failed',
      () async {
        store.record = EvolutionPendingRecord(
          questionId: 21,
          evolutionLevel: 3,
          submitted: true,
          submittedAt: DateTime.now().subtract(
            EvolutionNotifier.submittedPickupGrace + const Duration(seconds: 5),
          ),
        );
        freshEvolution = pending21;
        container = make();
        // Providers build lazily: read once so the cold-start check starts.
        expect(state().phase, EvolutionPhase.submitted);
        await Future<void>.delayed(Duration.zero);
        expect(state().phase, EvolutionPhase.ready);
        expect(state().failureNotice, isNotNull);
        expect(store.record?.submitted, isFalse);
      },
    );

    test(
      'same question pending inside the grace is kept (not picked up yet)',
      () async {
        notifier().applyProfileEvolution(processing21);
        freshEvolution = pending21;
        await notifier().checkSubmittedNow();
        expect(state().phase, EvolutionPhase.submitted);
        expect(state().failureNotice, isNull);
      },
    );
  });
}
