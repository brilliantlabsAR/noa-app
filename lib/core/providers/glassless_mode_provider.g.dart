// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'glassless_mode_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// When enabled, the app uses the phone microphone for NOA sessions instead of
/// Halo BLE. Persisted across launches via [UserPrefs.glasslessModeEnabled].

@ProviderFor(GlasslessModeNotifier)
final glasslessModeNotifierProvider = GlasslessModeNotifierProvider._();

/// When enabled, the app uses the phone microphone for NOA sessions instead of
/// Halo BLE. Persisted across launches via [UserPrefs.glasslessModeEnabled].
final class GlasslessModeNotifierProvider
    extends $NotifierProvider<GlasslessModeNotifier, bool> {
  /// When enabled, the app uses the phone microphone for NOA sessions instead of
  /// Halo BLE. Persisted across launches via [UserPrefs.glasslessModeEnabled].
  GlasslessModeNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'glasslessModeNotifierProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$glasslessModeNotifierHash();

  @$internal
  @override
  GlasslessModeNotifier create() => GlasslessModeNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$glasslessModeNotifierHash() =>
    r'a1cff284596db7fe50fe2b712194be4759be3684';

/// When enabled, the app uses the phone microphone for NOA sessions instead of
/// Halo BLE. Persisted across launches via [UserPrefs.glasslessModeEnabled].

abstract class _$GlasslessModeNotifier extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
