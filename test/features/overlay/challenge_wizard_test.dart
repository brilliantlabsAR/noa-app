import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/state/app_state.dart';
import 'package:noa/core/state/app_state_manager.dart';
import 'package:noa/features/chat/providers/chat_overlay_provider.dart';
import 'package:noa/features/overlay/providers/challenge_wizard_provider.dart';
import 'package:noa/services/game_gateway_service.dart';

/// Records create calls; fails them so the test stops before the sent path.
class _FakeGateway implements GameGatewayService {
  final List<String> creates = [];

  @override
  Future<Map<String, dynamic>> createPvpChallenge({
    required String defenderId,
  }) async {
    creates.add(defenderId);
    throw StateError('stop after create');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatOverlay extends ChatOverlayNotifier {
  @override
  ChatOverlayData build() => const ChatOverlayData();

  @override
  void collapseOverlay() {}
}

/// Game features on (the default), without the real manager's storage.
class _GameOnState extends AppStateManager {
  @override
  AppState build() => const AppState();
}

const _opponent = ChallengeOpponentData(userId: 'u2', name: 'Sam');

(ProviderContainer, _FakeGateway) _start() {
  final gateway = _FakeGateway();
  final container = ProviderContainer(
    overrides: [
      gameGatewayServiceProvider.overrideWithValue(gateway),
      chatOverlayNotifierProvider.overrideWith(_FakeChatOverlay.new),
      appStateManagerProvider.overrideWith(_GameOnState.new),
    ],
  );
  addTearDown(container.dispose);
  container.read(challengeWizardProvider.notifier).start(_opponent);
  return (container, gateway);
}

void main() {
  test('opens straight on the quiz card — nothing to type', () {
    final (container, gateway) = _start();
    final state = container.read(challengeWizardProvider);
    expect(state.isActive, isTrue);
    expect(state.step, ChallengeWizardStep.confirm);
    expect(state.opponent?.userId, 'u2');
    expect(gateway.creates, isEmpty);
  });

  test(
    'send creates with only the defender; a failure returns to the card',
    () async {
      final (container, gateway) = _start();
      await container.read(challengeWizardProvider.notifier).sendChallenge();
      expect(gateway.creates, ['u2']);
      final state = container.read(challengeWizardProvider);
      expect(state.step, ChallengeWizardStep.confirm);
      expect(state.errorMessage, isNotNull);
    },
  );

  test('cancel closes without creating', () {
    final (container, gateway) = _start();
    container.read(challengeWizardProvider.notifier).dismiss();
    expect(container.read(challengeWizardProvider).isActive, isFalse);
    expect(gateway.creates, isEmpty);
  });
}
