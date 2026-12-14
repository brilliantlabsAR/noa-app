// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'category_expansion_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Category expansion provider with smart expansion logic

@ProviderFor(CategoryExpansionNotifier)
final categoryExpansionNotifierProvider = CategoryExpansionNotifierProvider._();

/// Category expansion provider with smart expansion logic
final class CategoryExpansionNotifierProvider
    extends
        $NotifierProvider<CategoryExpansionNotifier, CategoryExpansionState> {
  /// Category expansion provider with smart expansion logic
  CategoryExpansionNotifierProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'categoryExpansionNotifierProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$categoryExpansionNotifierHash();

  @$internal
  @override
  CategoryExpansionNotifier create() => CategoryExpansionNotifier();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CategoryExpansionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CategoryExpansionState>(value),
    );
  }
}

String _$categoryExpansionNotifierHash() =>
    r'93945d87229ef8ce5701fc66fb8ebe61f1de29cd';

/// Category expansion provider with smart expansion logic

abstract class _$CategoryExpansionNotifier
    extends $Notifier<CategoryExpansionState> {
  CategoryExpansionState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<CategoryExpansionState, CategoryExpansionState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<CategoryExpansionState, CategoryExpansionState>,
              CategoryExpansionState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
