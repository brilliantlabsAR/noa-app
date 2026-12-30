import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:noa/core/constants/interaction_constants.dart';
import 'package:noa/features/avatar/models/avatar_event.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_avatar_event.dart';
import 'package:noa/features/avatar/name_prompt/name_prompt_notifier.dart';
import 'package:noa/features/avatar/providers/avatar_events_provider.dart';
import 'package:noa/features/avatar/providers/hero_avatar_layer_visibility_provider.dart';
import 'package:noa/features/avatar/widgets/avatar_event_callout_layer.dart';
import 'package:noa/features/onboarding/models/first_run_guide_models.dart';
import 'package:noa/features/onboarding/providers/first_run_guide_provider.dart';
import 'package:noa/features/onboarding/providers/location_gate_provider.dart';
import 'package:noa/features/onboarding/providers/noa_tutorial_provider.dart';
import 'package:noa/features/permissions/providers/permission_consent_provider.dart';
import 'package:noa/features/profile/providers/profile_provider.dart';
import 'package:noa/models/api/user_profile_detail.dart';
import 'package:noa/services/app_overlay_manager.dart';

const _nameless = UserProfileDetail(
  userId: 'u1',
  name: '',
  isUserOnboarded: true,
  genesisState: 'hatched',
  genesisOnboardingStep: 5,
);

class _FakeProfile extends Profile {
  _FakeProfile(this.profile);

  final UserProfileDetail? profile;

  @override
  Future<UserProfileDetail?> build() async => profile;
}

class _FakeConsent extends PermissionConsentNotifier {
  _FakeConsent(this.initial);

  final PermissionConsentState initial;

  @override
  PermissionConsentState build() => initial;
}

class _FakeTutorial extends NoaTutorial {
  _FakeTutorial(this.initial);

  final NoaTutorialState initial;

  @override
  NoaTutorialState build() => initial;
}

class _FakeGuide extends FirstRunGuideNotifier {
  _FakeGuide(this.initial);

  final FirstRunGuideState initial;

  @override
  FirstRunGuideState build() => initial;
}

class _FakeGate extends LocationGateNotifier {
  _FakeGate(this.initial);

  final LocationGateState initial;

  @override
  LocationGateState build() => initial;
}

Future<ProviderContainer> _make({
  UserProfileDetail? profile = _nameless,
  PermissionConsentState consent = const PermissionConsentState(
    sheetCompleted: true,
  ),
  NoaTutorialState tutorial = const NoaTutorialState(hydrated: true),
  FirstRunGuideStep guideStep = FirstRunGuideStep.done,
  LocationGateState gate = const LocationGateState(
    status: LocationGateStatus.granted,
  ),
}) async {
  final container = ProviderContainer(
    overrides: [
      profileProvider.overrideWith(() => _FakeProfile(profile)),
      permissionConsentNotifierProvider.overrideWith(
        () => _FakeConsent(consent),
      ),
      noaTutorialProvider.overrideWith(() => _FakeTutorial(tutorial)),
      firstRunGuideProvider.overrideWith(
        () => _FakeGuide(FirstRunGuideState(step: guideStep, hydrated: true)),
      ),
      locationGateProvider.overrideWith(() => _FakeGate(gate)),
    ],
  );
  addTearDown(container.dispose);
  await container.read(profileProvider.future);
  return container;
}

void main() {
  test('a player with no name gets the callout, and nothing opens', () async {
    final c = await _make();
    final event = c.read(namePromptAvatarEventProvider);
    expect(event?.kind, AvatarEventKind.namePrompt);
    expect(event?.calloutLabel, InteractionConstants.namePromptCallout);
    expect(event?.needsPlayer, isTrue);
    expect(c.read(namePromptNotifierProvider).isConversationActive, isFalse);
  });

  test('a named or not loaded profile has no callout', () async {
    final named = await _make(profile: _nameless.copyWith(name: 'Bramble'));
    expect(named.read(namePromptAvatarEventProvider), isNull);
    final missing = await _make(profile: null);
    expect(missing.read(namePromptAvatarEventProvider), isNull);
  });

  test('waits while a setup step is on screen', () async {
    final sheet = await _make(
      consent: const PermissionConsentState(
        sheetCompleted: true,
        showSheet: true,
      ),
    );
    expect(sheet.read(namePromptAvatarEventProvider), isNull);
    final coach = await _make(
      tutorial: const NoaTutorialState(hydrated: true, isActive: true),
    );
    expect(coach.read(namePromptAvatarEventProvider), isNull);
    final location = await _make(
      gate: const LocationGateState(status: LocationGateStatus.softAsk),
    );
    expect(location.read(namePromptAvatarEventProvider), isNull);
    final lesson = await _make(guideStep: FirstRunGuideStep.talkToNoa);
    expect(lesson.read(namePromptAvatarEventProvider), isNull);
  });

  for (final size in const [Size(320, 568), Size(430, 932)]) {
    testWidgets('the callout shows and a tap opens the prompt at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final c = await _make();
      final event = c.read(namePromptAvatarEventProvider)!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            avatarEventsProvider.overrideWithValue([event]),
            profileProvider.overrideWith(() => _FakeProfile(_nameless)),
            heroAvatarLayerVisibleProvider.overrideWithValue(true),
            exposeHatchedAvatarBytesProvider.overrideWithValue(true),
            appOverlayManagerProvider.overrideWithValue(false),
          ],
          child: const MaterialApp(
            home: Scaffold(body: Stack(children: [AvatarEventCalloutLayer()])),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ref = ProviderScope.containerOf(
        tester.element(find.byType(AvatarEventCalloutLayer)),
      );
      await ref.read(profileProvider.future);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(InteractionConstants.namePromptCallout));
      final prompt = ref.read(namePromptNotifierProvider);
      expect(prompt.isConversationActive, isTrue);
      expect(prompt.question, InteractionConstants.namePromptQuestion);
    });
  }
}
