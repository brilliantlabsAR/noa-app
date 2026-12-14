// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'page_controller_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Persistent PageController for Home | MiniApps.
/// initialPage: 0 (home).

@ProviderFor(pageController)
final pageControllerProvider = PageControllerProvider._();

/// Persistent PageController for Home | MiniApps.
/// initialPage: 0 (home).

final class PageControllerProvider
    extends $FunctionalProvider<PageController, PageController, PageController>
    with $Provider<PageController> {
  /// Persistent PageController for Home | MiniApps.
  /// initialPage: 0 (home).
  PageControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pageControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pageControllerHash();

  @$internal
  @override
  $ProviderElement<PageController> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PageController create(Ref ref) {
    return pageController(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PageController value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PageController>(value),
    );
  }
}

String _$pageControllerHash() => r'ca0a578b0a14db9d24dde9c549f8f92acc2f3236';

@ProviderFor(PageControllerNavigator)
final pageControllerNavigatorProvider = PageControllerNavigatorProvider._();

final class PageControllerNavigatorProvider
    extends $NotifierProvider<PageControllerNavigator, void> {
  PageControllerNavigatorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pageControllerNavigatorProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pageControllerNavigatorHash();

  @$internal
  @override
  PageControllerNavigator create() => PageControllerNavigator();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$pageControllerNavigatorHash() =>
    r'6f09a79e1c23c26e38ffd5b98d3627499b69ec3b';

abstract class _$PageControllerNavigator extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
