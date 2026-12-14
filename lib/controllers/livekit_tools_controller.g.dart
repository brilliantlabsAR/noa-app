// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'livekit_tools_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Manages registration and cleanup of LiveKit RPC tools.

@ProviderFor(LivekitToolsController)
final livekitToolsControllerProvider = LivekitToolsControllerProvider._();

/// Manages registration and cleanup of LiveKit RPC tools.
final class LivekitToolsControllerProvider
    extends $NotifierProvider<LivekitToolsController, Set<String>> {
  /// Manages registration and cleanup of LiveKit RPC tools.
  LivekitToolsControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'livekitToolsControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$livekitToolsControllerHash();

  @$internal
  @override
  LivekitToolsController create() => LivekitToolsController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String>>(value),
    );
  }
}

String _$livekitToolsControllerHash() =>
    r'519d8858f828cc5cd66cf5e86e9818838bfa1520';

/// Manages registration and cleanup of LiveKit RPC tools.

abstract class _$LivekitToolsController extends $Notifier<Set<String>> {
  Set<String> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<String>, Set<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<String>, Set<String>>,
              Set<String>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
