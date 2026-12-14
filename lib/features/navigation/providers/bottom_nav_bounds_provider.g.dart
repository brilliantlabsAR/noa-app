// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'bottom_nav_bounds_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Holds the global Rect (in overlay coordinates) covering the entire bottom
/// navigation row area. Optional; null until first layout completes.

@ProviderFor(BottomNavRect)
final bottomNavRectProvider = BottomNavRectProvider._();

/// Holds the global Rect (in overlay coordinates) covering the entire bottom
/// navigation row area. Optional; null until first layout completes.
final class BottomNavRectProvider
    extends $NotifierProvider<BottomNavRect, BottomNavBounds?> {
  /// Holds the global Rect (in overlay coordinates) covering the entire bottom
  /// navigation row area. Optional; null until first layout completes.
  BottomNavRectProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bottomNavRectProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bottomNavRectHash();

  @$internal
  @override
  BottomNavRect create() => BottomNavRect();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BottomNavBounds? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BottomNavBounds?>(value),
    );
  }
}

String _$bottomNavRectHash() => r'd46c422187d2744796252403a305603c39b8a501';

/// Holds the global Rect (in overlay coordinates) covering the entire bottom
/// navigation row area. Optional; null until first layout completes.

abstract class _$BottomNavRect extends $Notifier<BottomNavBounds?> {
  BottomNavBounds? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<BottomNavBounds?, BottomNavBounds?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<BottomNavBounds?, BottomNavBounds?>,
              BottomNavBounds?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
