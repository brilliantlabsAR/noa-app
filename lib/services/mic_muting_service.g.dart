// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mic_muting_service.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(MicMutingService)
final micMutingServiceProvider = MicMutingServiceProvider._();

final class MicMutingServiceProvider
    extends $NotifierProvider<MicMutingService, bool> {
  MicMutingServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'micMutingServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$micMutingServiceHash();

  @$internal
  @override
  MicMutingService create() => MicMutingService();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$micMutingServiceHash() => r'3d458e9bd3b9f4d60c5827296c0c3e3c47a04a5e';

abstract class _$MicMutingService extends $Notifier<bool> {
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
