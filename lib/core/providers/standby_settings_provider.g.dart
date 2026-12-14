// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'standby_settings_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(StandbySettingsNotifier)
final standbySettingsNotifierProvider = StandbySettingsNotifierProvider._();

final class StandbySettingsNotifierProvider
    extends $NotifierProvider<StandbySettingsNotifier, StandbySettings> {
  StandbySettingsNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'standbySettingsNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$standbySettingsNotifierHash();

  @$internal
  @override
  StandbySettingsNotifier create() => StandbySettingsNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(StandbySettings value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<StandbySettings>(value),
    );
  }
}

String _$standbySettingsNotifierHash() =>
    r'c5404b311f16a137a39d35f82bea546f15ab9cb8';

abstract class _$StandbySettingsNotifier extends $Notifier<StandbySettings> {
  StandbySettings build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<StandbySettings, StandbySettings>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<StandbySettings, StandbySettings>,
              StandbySettings,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
