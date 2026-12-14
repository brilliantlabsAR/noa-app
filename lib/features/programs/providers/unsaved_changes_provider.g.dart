// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'unsaved_changes_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(UnsavedChangesNotifier)
final unsavedChangesNotifierProvider = UnsavedChangesNotifierProvider._();

final class UnsavedChangesNotifierProvider
    extends $NotifierProvider<UnsavedChangesNotifier, UnsavedChangesState> {
  UnsavedChangesNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unsavedChangesNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unsavedChangesNotifierHash();

  @$internal
  @override
  UnsavedChangesNotifier create() => UnsavedChangesNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UnsavedChangesState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UnsavedChangesState>(value),
    );
  }
}

String _$unsavedChangesNotifierHash() =>
    r'e7d6bd0b3472b4bbd0efd0ebe3327fc5cdf45e22';

abstract class _$UnsavedChangesNotifier extends $Notifier<UnsavedChangesState> {
  UnsavedChangesState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<UnsavedChangesState, UnsavedChangesState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<UnsavedChangesState, UnsavedChangesState>,
              UnsavedChangesState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
