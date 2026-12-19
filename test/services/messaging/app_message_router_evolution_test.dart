import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/api/repositories/evolution_repository.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/evolution/models/evolution_state.dart';
import 'package:noa/features/evolution/providers/evolution_notifier.dart';
import 'package:noa/features/evolution/services/evolution_pending_store.dart';
import 'package:noa/models/api/evolution_payloads.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_router.dart';

class _NoopRepo implements EvolutionRepositoryContract {
  @override
  Future<EvolutionQuestionPayload> getQuestion() => throw UnimplementedError();

  @override
  Future<EvolutionAnswerResponse> submitAnswers({
    required int questionId,
    required List<String> answers,
  }) => throw UnimplementedError();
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

/// Game features on (the default), without the real manager's storage.
class _GameOnState extends AppStateManager {
  @override
  AppState build() => const AppState();
}

void main() {
  test(
    'WS evolution_questions_ready is dispatched to EvolutionNotifier',
    () async {
      final store = _MemoryStore();
      final container = ProviderContainer(
        overrides: [
          evolutionRepositoryProvider.overrideWithValue(_NoopRepo()),
          evolutionPendingStoreProvider.overrideWithValue(store),
          appStateManagerProvider.overrideWith(_GameOnState.new),
        ],
      );
      addTearDown(container.dispose);

      final router = container.read(appMessageRouterProvider);
      const data = {'question_id': 42, 'evolution_level': 1};
      const message = AppMessage(
        channel: AppMessageChannel.websocket,
        type: EvolutionFcmTypes.questionsReady,
        category: EvolutionFcmTypes.category,
        silent: true,
        raw: {
          'type': EvolutionFcmTypes.questionsReady,
          'category': 'evolution',
          'persist': false,
          'data': data,
        },
        flat: {'type': EvolutionFcmTypes.questionsReady, ...data},
      );

      final routed = await router.route(message);
      expect(routed, isTrue);
      final state = container.read(evolutionNotifierProvider);
      expect(state.phase, EvolutionPhase.ready);
      expect(state.pendingQuestionId, 42);
      expect(store.record?.questionId, 42);

      // Same event again is deduped on the data path.
      expect(await router.route(message), isFalse);
    },
  );
}
