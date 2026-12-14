// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'noa_tutorial_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(NoaTutorial)
final noaTutorialProvider = NoaTutorialProvider._();

final class NoaTutorialProvider
    extends $NotifierProvider<NoaTutorial, NoaTutorialState> {
  NoaTutorialProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'noaTutorialProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$noaTutorialHash();

  @$internal
  @override
  NoaTutorial create() => NoaTutorial();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(NoaTutorialState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<NoaTutorialState>(value),
    );
  }
}

String _$noaTutorialHash() => r'0463e8d59cfe627c6438c677ab91fb2c7b2b24c3';

abstract class _$NoaTutorial extends $Notifier<NoaTutorialState> {
  NoaTutorialState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<NoaTutorialState, NoaTutorialState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<NoaTutorialState, NoaTutorialState>,
              NoaTutorialState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
