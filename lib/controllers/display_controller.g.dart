// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'display_controller.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Centralizes text rendering on the Frame so status and info messages
/// do not stomp each other, and allows batching.
/// Convention:
/// - Status goes on the first line (y=1)
/// - Informational messages start at y=24 to leave room for status

@ProviderFor(DisplayController)
final displayControllerProvider = DisplayControllerProvider._();

/// Centralizes text rendering on the Frame so status and info messages
/// do not stomp each other, and allows batching.
/// Convention:
/// - Status goes on the first line (y=1)
/// - Informational messages start at y=24 to leave room for status
final class DisplayControllerProvider
    extends $NotifierProvider<DisplayController, bool> {
  /// Centralizes text rendering on the Frame so status and info messages
  /// do not stomp each other, and allows batching.
  /// Convention:
  /// - Status goes on the first line (y=1)
  /// - Informational messages start at y=24 to leave room for status
  DisplayControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'displayControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$displayControllerHash();

  @$internal
  @override
  DisplayController create() => DisplayController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$displayControllerHash() => r'b125f170a846106dbe755ccd9739f480b782fce6';

/// Centralizes text rendering on the Frame so status and info messages
/// do not stomp each other, and allows batching.
/// Convention:
/// - Status goes on the first line (y=1)
/// - Informational messages start at y=24 to leave room for status

abstract class _$DisplayController extends $Notifier<bool> {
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
