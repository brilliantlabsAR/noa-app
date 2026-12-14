// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'onboarding_journey_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Central onboarding owner. Presenters (tutorial bubble, Settings coaches,
/// map tour) follow [OnboardingJourneyState.step]; they do not pick the next
/// step themselves.

@ProviderFor(OnboardingJourney)
final onboardingJourneyProvider = OnboardingJourneyProvider._();

/// Central onboarding owner. Presenters (tutorial bubble, Settings coaches,
/// map tour) follow [OnboardingJourneyState.step]; they do not pick the next
/// step themselves.
final class OnboardingJourneyProvider
    extends $NotifierProvider<OnboardingJourney, OnboardingJourneyState> {
  /// Central onboarding owner. Presenters (tutorial bubble, Settings coaches,
  /// map tour) follow [OnboardingJourneyState.step]; they do not pick the next
  /// step themselves.
  OnboardingJourneyProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'onboardingJourneyProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$onboardingJourneyHash();

  @$internal
  @override
  OnboardingJourney create() => OnboardingJourney();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(OnboardingJourneyState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<OnboardingJourneyState>(value),
    );
  }
}

String _$onboardingJourneyHash() => r'9568def046878f57bfaad6c7bb41b00d5c9d5fa8';

/// Central onboarding owner. Presenters (tutorial bubble, Settings coaches,
/// map tour) follow [OnboardingJourneyState.step]; they do not pick the next
/// step themselves.

abstract class _$OnboardingJourney extends $Notifier<OnboardingJourneyState> {
  OnboardingJourneyState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<OnboardingJourneyState, OnboardingJourneyState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<OnboardingJourneyState, OnboardingJourneyState>,
              OnboardingJourneyState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
