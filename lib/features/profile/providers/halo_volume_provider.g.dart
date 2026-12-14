// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'halo_volume_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(HaloVolume)
final haloVolumeProvider = HaloVolumeProvider._();

final class HaloVolumeProvider extends $NotifierProvider<HaloVolume, double> {
  HaloVolumeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'haloVolumeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$haloVolumeHash();

  @$internal
  @override
  HaloVolume create() => HaloVolume();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(double value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<double>(value),
    );
  }
}

String _$haloVolumeHash() => r'3cba56f56aaafda07aada587faa0e23e15d993c8';

abstract class _$HaloVolume extends $Notifier<double> {
  double build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<double, double>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<double, double>,
              double,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
