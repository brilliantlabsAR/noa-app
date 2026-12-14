// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'coach_mark_keys_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Shared GlobalKeys for the home page elements that need coach marks
/// or measurement. Kept alive so they survive rebuilds.

@ProviderFor(CoachMarkKeys)
final coachMarkKeysProvider = CoachMarkKeysProvider._();

/// Shared GlobalKeys for the home page elements that need coach marks
/// or measurement. Kept alive so they survive rebuilds.
final class CoachMarkKeysProvider
    extends $NotifierProvider<CoachMarkKeys, HomeCoachMarkKeys> {
  /// Shared GlobalKeys for the home page elements that need coach marks
  /// or measurement. Kept alive so they survive rebuilds.
  CoachMarkKeysProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'coachMarkKeysProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$coachMarkKeysHash();

  @$internal
  @override
  CoachMarkKeys create() => CoachMarkKeys();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(HomeCoachMarkKeys value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<HomeCoachMarkKeys>(value),
    );
  }
}

String _$coachMarkKeysHash() => r'85514ae2bad75bfd196e74cab421c0df208fab48';

/// Shared GlobalKeys for the home page elements that need coach marks
/// or measurement. Kept alive so they survive rebuilds.

abstract class _$CoachMarkKeys extends $Notifier<HomeCoachMarkKeys> {
  HomeCoachMarkKeys build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<HomeCoachMarkKeys, HomeCoachMarkKeys>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<HomeCoachMarkKeys, HomeCoachMarkKeys>,
              HomeCoachMarkKeys,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
