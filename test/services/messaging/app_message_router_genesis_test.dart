import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:noa/core/constants/fcm_types.dart';
import 'package:noa/features/avatar/genesis/models/genesis_v3_models.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/services/messaging/app_message.dart';
import 'package:noa/services/messaging/app_message_channel.dart';
import 'package:noa/services/messaging/app_message_router.dart';

class _RecordingGuide extends FirstRunGuideNotifier {
  int hatchFailedCalls = 0;
  GenesisHatchRefusal? lastRefusal;

  @override
  FirstRunGuideState build() => const FirstRunGuideState(
    step: FirstRunGuideStep.voiceNote,
    hydrated: true,
  );

  @override
  void onHatchFailed({
    String? inboxNotificationId,
    GenesisHatchRefusal? refusal,
  }) {
    hatchFailedCalls++;
    lastRefusal = refusal;
  }
}

void main() {
  test('silent WS genesis_hatch_failed reaches the first-run guide', () async {
    final guide = _RecordingGuide();
    final container = ProviderContainer(
      overrides: [firstRunGuideProvider.overrideWith(() => guide)],
    );
    addTearDown(container.dispose);
    container.read(firstRunGuideProvider);

    final router = container.read(appMessageRouterProvider);
    const message = AppMessage(
      channel: AppMessageChannel.websocket,
      type: GenesisFcmTypes.hatchFailed,
      category: 'genesis',
      silent: true,
      raw: {
        'type': GenesisFcmTypes.hatchFailed,
        'category': 'genesis',
        'silent': true,
      },
      flat: {'type': GenesisFcmTypes.hatchFailed, 'category': 'genesis'},
    );

    expect(await router.route(message), isTrue);
    expect(guide.hatchFailedCalls, 1);
    expect(guide.lastRefusal, isNull);
  });

  test('a refused hatch reaches the guide with its body and steps', () async {
    final guide = _RecordingGuide();
    final container = ProviderContainer(
      overrides: [firstRunGuideProvider.overrideWith(() => guide)],
    );
    addTearDown(container.dispose);
    container.read(firstRunGuideProvider);

    final router = container.read(appMessageRouterProvider);
    const raw = {
      'type': GenesisFcmTypes.hatchFailed,
      'category': 'genesis',
      'reason': 'character_refused',
      'edit_onboarding_steps': '[1, 2]',
    };
    const message = AppMessage(
      channel: AppMessageChannel.websocket,
      type: GenesisFcmTypes.hatchFailed,
      category: 'genesis',
      silent: true,
      raw: raw,
      // The text the player reads (the push body), in the flat payload.
      flat: {...raw, 'body': 'Too like a known character.'},
    );

    expect(await router.route(message), isTrue);
    expect(guide.lastRefusal?.message, 'Too like a known character.');
    expect(guide.lastRefusal?.editSteps, [1, 2]);
  });
}
